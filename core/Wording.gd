class_name Wording
extends RefCounted
## Fills the numbers of a table into its text, so that a text never says something else than the rule does.
## "{haste}" is the number itself, "{haste%}" the same number as a percentage.


static func fill(text: String, numbers: Dictionary, extra: Dictionary = {}) -> String:
	for key: String in extra:
		text = text.replace("{%s}" % key, "[b]%s[/b]" % extra[key])
	for key: String in numbers:
		var value: Variant = numbers[key]
		if value is float or value is int:
			text = text.replace("{%s%%}" % key, "[b]%s%%[/b]" % String.num(absf(float(value)) * 100.0, 1).trim_suffix(".0"))
			text = text.replace("{%s}" % key, "[b]%s[/b]" % String.num(absf(float(value)), 1).trim_suffix(".0"))
	return text


## The same without the marks for bold letters.
static func plain(text: String) -> String:
	return text.replace("[b]", "").replace("[/b]", "")
