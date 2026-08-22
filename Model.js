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
    for (var i = 0; i < raw.length; i++) {
        var link = raw[i]
        var isLoopback = Array.isArray(link.flags) && link.flags.indexOf("LOOPBACK") !== -1
        if (isLoopback && !showLoopback) continue
        if (isDockerInterface(link.ifname) && !showDocker) continue

        var addrInfo = link.addr_info || []
        var addresses = []
        for (var j = 0; j < addrInfo.length; j++) {
            var a = addrInfo[j]
            if (a.family === "inet6" && !showIPv6) continue
            if (!a.local) continue
            addresses.push({
                family: a.family === "inet6" ? "6" : "4",
                address: a.local,
                prefixlen: a.prefixlen,
                scope: a.scope || ""
            })
        }
        if (addresses.length === 0) continue

        result.push({
            name: link.ifname || ("if" + i),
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

function fetchJson(url, hostLabel, callback) {
    var xhr = new XMLHttpRequest()
    var settled = false
    var aborted = false
    xhr.open("GET", url)
    xhr.setRequestHeader("Accept", "application/json")
    xhr.timeout = 8000
    xhr.ontimeout = function() {
        if (settled) return
        settled = true
        callback(null, hostLabel + " request timed out")
    }
    xhr.onreadystatechange = function() {
        if (xhr.readyState === XMLHttpRequest.HEADERS_RECEIVED) {
            var len = parseInt(xhr.getResponseHeader("Content-Length") || "0", 10)
            if (len > MAX_RESPONSE_BYTES) {
                aborted = true
                xhr.abort()
            }
            return
        }
        if (xhr.readyState === XMLHttpRequest.DONE) {
            if (settled) return
            settled = true
            if (aborted) {
                callback(null, hostLabel + " response too large")
                return
            }
            if (xhr.status === 200) {
                if (xhr.responseText.length > MAX_RESPONSE_BYTES) {
                    callback(null, hostLabel + " response too large")
                    return
                }
                try {
                    callback(JSON.parse(xhr.responseText), null)
                } catch (e) {
                    callback(null, "Failed to parse " + hostLabel + " response")
                }
            } else {
                callback(null, hostLabel + " error (" + xhr.status + ")")
            }
        }
    }
    xhr.send()
}

function fetchPublicInfo(callback) {
    fetchJson(PUBLIC_IP_URL_V4, "ipinfo.io", function(info, error) {
        callback(sanitizeInfo(info), error)
    })
}

function fetchPublicInfoV6(callback) {
    fetchJson(PUBLIC_IP_URL_V6, "v6.ipinfo.io", function(info, error) {
        callback(sanitizeInfo(info), error)
    })
}
