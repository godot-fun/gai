class_name HttpUtils
extends Object

const GOOGLE_CONNECTIVITY_CHECK_URL := "https://www.google.com/generate_204"
const CONNECTIVITY_CHECK_TIMEOUT_MILLIS := 5000


## Checks whether the current network can reach Google across the firewall.
## Uses Google's lightweight 204 endpoint; an optional proxy can be supplied for the check.
static func async_is_cross_firewall(timeout_millis: int = CONNECTIVITY_CHECK_TIMEOUT_MILLIS) -> bool:
	var response := await HttpHelper.async_get(GOOGLE_CONNECTIVITY_CHECK_URL, timeout_millis)
	return response.is_ok() and response.code == 204


static func is_https_url(url: String) -> bool:
	if StringUtils.is_blank(url):
		return false
	return url.strip_edges().begins_with("https://")

static func is_valid_http_url(url: String) -> bool:
	return url.begins_with("http://") || url.begins_with("https://")

## Parse once for HTTP connections. Proxies may use a bare host:port.
static func get_host_port_from_url(url: String) -> PairString:
	var authority := _remove_protocol(url).get_slice("/", 0).get_slice("?", 0).get_slice("#", 0)
	if authority.contains("\\"):
		return PairString.new("", 0)
	var address := authority.substr(authority.rfind("@") + 1)
	var colon := address.rfind(":")
	var has_port := colon > address.rfind("]")
	if not is_valid_http_url(url) and (address != url or not has_port):
		return PairString.new("", 0)
	var port := 443 if is_https_url(url) else 80
	if has_port:
		var raw := address.substr(colon + 1)
		if raw.length() > 5 or not raw.is_valid_int() or raw.begins_with("+"):
			return PairString.new("", 0)
		port = int(raw)
		if port < 1 or port > 65535:
			return PairString.new("", 0)
		address = address.left(colon)
	return PairString.new(normalize_host(address), port)


## Keep IPv6 brackets for HTTPClient and display.
static func normalize_host(address: String) -> String:
	if address.begins_with("[") and address.ends_with("]"):
		var ip := address.substr(1, address.length() - 2)
		return address if ip.contains(":") and ip.is_valid_ip_address() else ""
	var host := address.trim_suffix(".").to_lower()
	if host.is_empty() or host.length() > 253:
		return ""
	for part in host.split("."):
		if part.is_empty() or not ("h" + part.replace("-", "_")).is_valid_unicode_identifier():
			return ""
	return host


static func get_host_from_url(url: String) -> String:
	return get_host_port_from_url(url).key


static func get_port_from_url(url: String) -> int:
	return get_host_port_from_url(url).value


# https://www.google.com/search -> /search
static func get_path_from_url(url: String) -> String:
	var no_protocol := _remove_protocol(url)
	var slash_index := no_protocol.find("/")
	if slash_index != -1:
		return no_protocol.substr(slash_index)
	return "/"


static func has_header(headers: PackedStringArray, name: String) -> bool:
	var prefix := name.to_lower() + ":"
	for header: String in headers:
		if header.strip_edges().to_lower().begins_with(prefix):
			return true
	return false


## Resolves an absolute or relative URL reference against [param source_url].
static func resolve_redirect_url(source_url: String, location: String) -> String:
	var target := location.strip_edges()
	if is_valid_http_url(target):
		return target
	var scheme_end := source_url.find("://")
	if scheme_end < 0:
		return ""
	var scheme := source_url.substr(0, scheme_end)
	if target.begins_with("//"):
		return scheme + ":" + target
	var authority_start := scheme_end + 3
	var path_start := source_url.find("/", authority_start)
	var origin := source_url if path_start < 0 else source_url.substr(0, path_start)
	if target.begins_with("/"):
		return origin + target
	var source_path := "/" if path_start < 0 else source_url.substr(path_start)
	var query_index := source_path.find("?")
	if query_index >= 0:
		source_path = source_path.substr(0, query_index)
	var directory_end := source_path.rfind("/")
	var directory := "/" if directory_end < 0 else source_path.substr(0, directory_end + 1)
	return origin + directory + target


static func _remove_protocol(url: String) -> String:
	if url.begins_with("http://"):
		return url.substr(7)
	elif url.begins_with("https://"):
		return url.substr(8)
	return url
