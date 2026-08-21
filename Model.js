.pragma library

// ---------------------------------------------------------------------
// IP Info — data model
//
// Local addresses come from `ip -j addr show` (iproute2's JSON output),
// run as a one-shot Process by BarWidget.qml. Public IP/geolocation
// comes from the free https://ipinfo.io/json endpoint — no API token
// required for the basic response, but it's rate-limited, so keep
// pollSeconds reasonable (30s+).
// ---------------------------------------------------------------------

var PUBLIC_IP_URL = "https://ipinfo.io/json"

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

function fetchPublicInfo(callback) {
    var xhr = new XMLHttpRequest()
    var settled = false
    xhr.open("GET", PUBLIC_IP_URL)
    xhr.setRequestHeader("Accept", "application/json")
    xhr.timeout = 8000
    xhr.ontimeout = function() {
        if (settled) return
        settled = true
        callback(null, "ipinfo.io request timed out")
    }
    xhr.onreadystatechange = function() {
        if (xhr.readyState === XMLHttpRequest.DONE) {
            if (settled) return
            settled = true
            if (xhr.status === 200) {
                try {
                    callback(JSON.parse(xhr.responseText), null)
                } catch (e) {
                    callback(null, "Failed to parse ipinfo.io response")
                }
            } else {
                callback(null, "ipinfo.io error (" + xhr.status + ")")
            }
        }
    }
    xhr.send()
}
