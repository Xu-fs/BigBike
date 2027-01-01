extends RefCounted
## Field observation and the automated driver must never share player records.
static func file(name: String) -> String:
	var args := OS.get_cmdline_user_args()
	if "--bb-test" in args or "--bb-field" in args:
		var folder := OS.get_environment("BB_QA_DIR")
		return folder.path_join(name) if folder.is_absolute_path() else ""
	return "user://" + name
