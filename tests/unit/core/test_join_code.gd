extends GutTest
## JoinCode (E4): the text a friend types to join a session.

const PASSWORD: PackedByteArray = [0xDE, 0xAD, 0xBE, 0xEF]


func test_a_code_round_trips_the_address_port_and_password() -> void:
	var text: String = JoinCode.make("203.0.113.42", JoinCode.DEFAULT_PORT, PASSWORD).encode()
	assert_eq(text.length(), 19, "16 characters in groups of four: %s" % text)
	var code: JoinCode = JoinCode.decode(text)
	assert_not_null(code)
	assert_eq(code.address, "203.0.113.42")
	assert_eq(code.port, JoinCode.DEFAULT_PORT)
	assert_eq(code.password, PASSWORD)


func test_a_custom_port_makes_the_code_longer() -> void:
	var text: String = JoinCode.make("192.168.1.20", 31337, PASSWORD).encode()
	assert_eq(text.replace("-", "").length(), 20)
	assert_eq(JoinCode.decode(text).port, 31337)


func test_case_dashes_and_look_alike_letters_dont_matter() -> void:
	var text: String = JoinCode.make("10.0.0.7", JoinCode.DEFAULT_PORT, PASSWORD).encode()
	var sloppy: String = text.replace("-", " ").to_lower().replace("0", "o").replace("1", "l")
	var code: JoinCode = JoinCode.decode(sloppy)
	assert_not_null(code)
	assert_eq(code.address, "10.0.0.7")


func test_a_typo_is_caught() -> void:
	var text: String = JoinCode.make("203.0.113.42", JoinCode.DEFAULT_PORT, PASSWORD).encode()
	var misses: int = 0
	for i: int in text.length():
		if text[i] == "-":
			continue
		var swapped: String = "2" if text[i] != "2" else "3"
		if JoinCode.decode(text.substr(0, i) + swapped + text.substr(i + 1)) != null:
			misses += 1
	assert_lte(misses, 1, "one wrong character almost never passes the check byte")
	assert_null(JoinCode.decode(text.substr(0, 10)), "too short")
	assert_null(JoinCode.decode("not a code!"))


func test_only_ipv4_fits_for_now() -> void:
	assert_eq(JoinCode.make("::1", JoinCode.DEFAULT_PORT, PASSWORD).encode(), "")
	assert_eq(JoinCode.make("300.1.1.1", JoinCode.DEFAULT_PORT, PASSWORD).encode(), "")


func test_passwords_are_random() -> void:
	assert_eq(JoinCode.new_password().size(), JoinCode.PASSWORD_BYTES)
	assert_ne(JoinCode.new_password(), JoinCode.new_password())
