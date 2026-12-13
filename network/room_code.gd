extends RefCounted
## A four-character room code to type instead of an address. The alphabet has 32 symbols
## and leaves out 0, O, 1 and I. The code holds 20 bits: a 4-bit check, then the host's third
## and fourth IPv4 octets. The joiner adds the first two octets from its own address on the
## same network, so a code works on /24 and /16 home networks. Discovery stays the main path.

const ALPHABET := "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
const LENGTH := 4


## The code for an IPv4 address, or "" for anything else.
static func encode(address: String) -> String:
	var octets := _octets(address)
	if octets.is_empty():
		return ""
	var value := (_check(octets[2], octets[3]) << 16) | (octets[2] << 8) | octets[3]
	var code := ""
	for _index in range(LENGTH):
		code = ALPHABET[value & 31] + code
		value >>= 5
	return code


## Upper case, without spaces or dashes.
static func normalize(text: String) -> String:
	return text.strip_edges().to_upper().replace("-", "").replace(" ", "")


## True when the text should be read as a code rather than as an address.
static func looks_like_code(text: String) -> bool:
	var clean := normalize(text)
	return clean.length() == LENGTH and not clean.contains(".")


## The host address for a code on one of our own networks, or "" when the code is invalid.
## A local address in the same /24 wins; otherwise the best-ranked /16 is used.
static func decode(code: String, local_addresses: PackedStringArray) -> String:
	var text := normalize(code)
	if text.length() != LENGTH:
		return ""
	var value := 0
	for character in text:
		var digit := ALPHABET.find(character)
		if digit < 0:
			return ""
		value = (value << 5) | digit
	var third := (value >> 8) & 255
	var fourth := value & 255
	if value >> 16 != _check(third, fourth):
		return ""
	var best := ""
	var best_rank := 99
	for address in ranked(local_addresses):
		var octets := _octets(address)
		var rank := 0 if octets[2] == third else 1
		if rank < best_rank:
			best_rank = rank
			best = "%d.%d.%d.%d" % [octets[0], octets[1], third, fourth]
	return best


## Home Wi-Fi ranges first. Link-local, loopback and IPv6 addresses never reach other devices.
static func ranked(addresses: PackedStringArray) -> PackedStringArray:
	var ranked_items := []
	for address in addresses:
		var octets := _octets(address)
		if octets.is_empty() or octets[0] == 127 or octets[0] == 0 or (octets[0] == 169 and octets[1] == 254):
			continue
		var home := (octets[0] == 192 and octets[1] == 168) or octets[0] == 10 \
			or (octets[0] == 172 and octets[1] >= 16 and octets[1] <= 31)
		ranked_items.append([0 if home else 1, address])
	ranked_items.sort()
	var result := PackedStringArray()
	for item: Array in ranked_items:
		result.append(item[1])
	return result


static func _check(third: int, fourth: int) -> int:
	return (third * 7 + fourth * 11 + 5) % 16


static func _octets(address: String) -> Array[int]:
	var parts := address.strip_edges().split(".")
	var octets: Array[int] = []
	if parts.size() != 4:
		return octets
	for part in parts:
		if not part.is_valid_int() or int(part) < 0 or int(part) > 255:
			return [] as Array[int]
		octets.append(int(part))
	return octets
