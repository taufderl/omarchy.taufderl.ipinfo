.pragma library

// ---------------------------------------------------------------------
// IP Info — data model
//
// Local addresses come from `ip -j addr show` (iproute2's JSON output),
// run as a one-shot Process by BarWidget.qml. Public IP/geolocation comes
// from the free ipinfo.io JSON endpoints — no API token required for the
// basic response, but they're rate-limited, so keep pollSeconds reasonable
// (30s+). v6.ipinfo.io is a separate AAAA-only hostname that only answers
// over IPv6, which is how it reports the caller's public IPv6 address
// specifically instead of whichever family the OS happened to route
// ipinfo.io through; on an IPv4-only network it simply fails to connect.
// ---------------------------------------------------------------------

var PUBLIC_IP_URL_V4 = "https://ipinfo.io/json"
var PUBLIC_IP_URL_V6 = "https://v6.ipinfo.io/json"

// Docker creates docker0/br-<id> bridges and a veth<id> pair per running
// container; none of them are useful "which local IP am I on" info, so
// they're filtered out by default.
// veth ifnames from `ip -j addr` occasionally carry an "@ifN" peer-index
// suffix (matching plain `ip addr`'s "veth1a2b3c@if12" rendering).
var DOCKER_IFACE_PATTERN = /^(docker\d*|br-[0-9a-f]+|veth[0-9a-f]*)(@if\d+)?$/i

function isDockerInterface(name) {
    return DOCKER_IFACE_PATTERN.test(String(name || ""))
}

// `ip -j addr show` output is normally a few KB (under 5KB even on a
// machine with several Docker containers running) and stays under 75KB
// even at MAX_INTERFACES/MAX_ADDRESSES_PER_IFACE below with every
// optional field iproute2 emits populated. 128KiB keeps comfortable
// headroom over that worst case without leaving the cap so loose it
// stops meaning anything. The Process running it pipes through
// `head -c` (see ifaceCommand() below) so a swapped-out/hostile `ip`
// can't grow the shared shell by flooding stdout; the record/field caps
// are the second layer, bounding what gets retained even from a
// well-formed but enormous JSON body that squeaked in under the byte cap.
var MAX_IFACE_BYTES = 131072
var MAX_INTERFACES = 128
var MAX_ADDRESSES_PER_IFACE = 32

function ifaceCommand() {
    return ["sh", "-c", "ip -j addr show | head -c " + MAX_IFACE_BYTES]
}

// addr_info entries carry family "inet" / "inet6"; everything else
// (link-local scope, etc.) is left in so the caller can filter.
function parseInterfaces(jsonText, opts) {
    opts = opts || {}
    var showLoopback = opts.showLoopback === true
    var showIPv6 = opts.showIPv6 !== false
    var showDocker = opts.showDocker === true

    var raw
    try {
        raw = JSON.parse(jsonText)
    } catch (e) {
        return []
    }
    if (!Array.isArray(raw)) return []

    var result = []
    for (var i = 0; i < raw.length && result.length < MAX_INTERFACES; i++) {
        var link = raw[i]
        var isLoopback = Array.isArray(link.flags) && link.flags.indexOf("LOOPBACK") !== -1
        if (isLoopback && !showLoopback) continue
        if (isDockerInterface(link.ifname) && !showDocker) continue

        var addrInfo = link.addr_info || []
        var addresses = []
        for (var j = 0; j < addrInfo.length && addresses.length < MAX_ADDRESSES_PER_IFACE; j++) {
            var a = addrInfo[j]
            if (a.family === "inet6" && !showIPv6) continue
            if (!a.local) continue
            addresses.push({
                family: a.family === "inet6" ? "6" : "4",
                address: sanitizeField(a.local),
                prefixlen: a.prefixlen,
                scope: sanitizeField(a.scope || "")
            })
        }
        if (addresses.length === 0) continue

        result.push({
            name: sanitizeField(link.ifname || ("if" + i)),
            up: link.operstate === "UP" || (Array.isArray(link.flags) && link.flags.indexOf("UP") !== -1),
            addresses: addresses
        })
    }
    return result
}

function firstIPv4(interfaces) {
    for (var i = 0; i < interfaces.length; i++) {
        var addrs = interfaces[i].addresses
        for (var j = 0; j < addrs.length; j++) {
            if (addrs[j].family === "4") return addrs[j].address
        }
    }
    return ""
}

// ipinfo.io's free JSON responses are a few hundred bytes; anything wildly
// past that is either a broken proxy/captive portal or a hostile endpoint,
// so both requests refuse to buffer/parse past this regardless of what
// Content-Length (if any) claims.
var MAX_RESPONSE_BYTES = 65536

// ipinfo.io-controlled fields (ip/city/region/country/org) end up both in
// this panel's own Text elements and in the bar's tooltip string — the
// latter goes through Omarchy's shared tooltip, whose inner Text isn't
// ours to set textFormat on. Stripping angle brackets here means neither
// place can ever have a "<img src=...>"-style payload interpreted as
// markup, no matter how it's ultimately rendered.
function sanitizeField(v) {
    return String(v === undefined || v === null ? "" : v).replace(/[<>]/g, "")
}

function sanitizeInfo(info) {
    if (!info || typeof info !== "object") return info
    return {
        ip: sanitizeField(info.ip),
        city: sanitizeField(info.city),
        region: sanitizeField(info.region),
        country: sanitizeField(info.country),
        org: sanitizeField(info.org)
    }
}

// QML's own XMLHttpRequest has no way to abort mid-download: even with a
// Content-Length pre-check, a chunked (or falsely-labeled) response is
// still fully materialized into responseText before onreadystatechange
// ever reaches DONE, so a check made there runs after the damage is
// already done. curl's --max-filesize genuinely aborts the transfer
// itself once the byte count is exceeded, Content-Length or not — so
// requests go through a curl subprocess (via a QML Process — see
// BarWidget.qml) instead. The status is appended to stdout and split off
// here rather than using curl's own -f, so a non-200 response still
// surfaces as a specific, readable error message.
var STATUS_SENTINEL = "\n@@OMARCHY_HTTP_STATUS@@"

// Both URLs are fixed https:// constants, never user-configurable, so
// there's no legitimate reason to let curl fall back to plain http here.
function curlArgsFor(url) {
    return ["curl", "-sS",
        "--proto", "=https", "--proto-redir", "=https",
        "--max-filesize", String(MAX_RESPONSE_BYTES),
        "--max-time", "8",
        "-H", "Accept: application/json",
        "-w", STATUS_SENTINEL + "%{http_code}",
        "--", url]
}

function curlArgsV4() {
    return curlArgsFor(PUBLIC_IP_URL_V4)
}

function curlArgsV6() {
    return curlArgsFor(PUBLIC_IP_URL_V6)
}

// Turns one curl Process's (exitCode, stdout) into {info, error} — info
// is already sanitized (see sanitizeInfo() above), so callers never need
// to sanitize again.
function interpretCurlResult(exitCode, rawOutput, hostLabel) {
    if (exitCode === 63) return { info: null, error: hostLabel + " response too large" }
    if (exitCode === 28) return { info: null, error: hostLabel + " request timed out" }
    if (exitCode !== 0) return { info: null, error: "Could not reach " + hostLabel }

    var idx = rawOutput.lastIndexOf(STATUS_SENTINEL)
    if (idx === -1) return { info: null, error: "Failed to parse " + hostLabel + " response" }
    var status = parseInt(rawOutput.slice(idx + STATUS_SENTINEL.length), 10) || 0
    var body = rawOutput.slice(0, idx)

    if (status !== 200) return { info: null, error: hostLabel + " error (" + status + ")" }
    if (body.length > MAX_RESPONSE_BYTES) return { info: null, error: hostLabel + " response too large" }
    try {
        return { info: sanitizeInfo(JSON.parse(body)), error: null }
    } catch (e) {
        return { info: null, error: "Failed to parse " + hostLabel + " response" }
    }
}
