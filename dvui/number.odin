package dvui

import "base:intrinsics"
@(require) import "core:fmt"
@(require) import "core:math"
@(require) import "core:strconv"

// Characters which can be written into a text entry for the number. Characters which can be there by mistake, such as
// a comma, are not left out, because the rest could be a different number.
@(private)
number_characters :: proc($T: typeid) -> string {
	return "0123456789+-.,eE" when intrinsics.type_is_float(T) else "0123456789+-.,"
}

// Converts limits to the type of the number. Limits which are not set are the lowest and highest number of the type.
@(private)
number_limits :: proc($T: typeid, low, high: Maybe(f64)) -> (T, T) {
	when intrinsics.type_is_float(T) {
		return T(low.? or_else math.inf_f64(-1)), T(high.? or_else math.inf_f64(1))
	} else {
		l, h := min(T), max(T)
		if limit, ok := low.?; ok do l = number_from_f64(T, math.ceil(limit))
		if limit, ok := high.?; ok do h = number_from_f64(T, math.floor(limit))
		return l, h
	}
}

// Rounds to the closest number of the type. NaN is changed to zero for integers.
@(private)
number_from_f64 :: proc($T: typeid, value: f64) -> T {
	when intrinsics.type_is_float(T) {
		return T(value)
	} else {
		if value != value do return 0
		if value <= f64(min(T)) do return min(T)
		if value >= f64(max(T)) do return max(T)
		return T(math.round(value))
	}
}

// Like !=, but NaN is the same as NaN.
@(private)
number_differs :: proc(a, b: $T) -> bool {
	return a != b && (a == a || b == b)
}

// Writes as few digits as possible so that number_parse returns the same number.
@(private)
number_format :: proc(buf: []u8, value: $T) -> string {
	when intrinsics.type_is_float(T) {
		MAX_LENGTH :: 30
		text := strconv.write_float(buf, f64(value), 'f', -1, 8 * size_of(T), {})
		if len(text) > MAX_LENGTH do text = strconv.write_float(buf, f64(value), 'e', -1, 8 * size_of(T), {})
		return text
	} else {
		return fmt.bprintf(buf, "%d", value)
	}
}

// Numbers which are too small or too big are changed to the closest limit.
@(private)
number_parse :: proc(text: string, low, high: $T) -> (value: T, status: Text_Entry_Status) {
	if text == "" do return 0, .Empty
	when intrinsics.type_is_float(T) {
		// Too big numbers are infinite and not ok.
		parsed, count, _ := strconv.parse_f64_prefix(text)
		if count == 0 || count != len(text) || parsed != parsed do return 0, .Invalid
		value = T(parsed)
		if math.is_inf(f64(value), 1) do return high, .Too_Big
		if math.is_inf(f64(value), -1) do return low, .Too_Small
	} else {
		digits := text
		negative := digits[0] == '-'
		if negative || digits[0] == '+' do digits = digits[1:]
		if digits == "" do return 0, .Invalid
		limit := u128(max(T))
		if negative do limit = 0 if intrinsics.type_is_unsigned(T) else limit + 1
		magnitude: u128
		too_large := false
		for i in 0 ..< len(digits) {
			if digits[i] < '0' || digits[i] > '9' do return 0, .Invalid
			digit := u128(digits[i] - '0')
			if magnitude > (limit - min(digit, limit)) / 10 || digit > limit do too_large = true
			if !too_large do magnitude = 10 * magnitude + digit
		}
		if too_large && negative do return low, .Too_Small
		if too_large do return high, .Too_Big
		value = T(magnitude)
		// The lowest number does not have a positive counterpart, but wrapping gives the right result.
		if negative do value = 0 - value
	}
	if value < low do return low, .Too_Small
	if value > high do return high, .Too_Big
	return value, .Valid
}
