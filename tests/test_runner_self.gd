extends "res://tests/base_test.gd"
## Self-tests of the runner's crash detection (tests/script_error_watch.gd).

const Watch := preload("res://tests/script_error_watch.gd")
const Crashing := preload("res://tests/fixtures/crashing_fixture.gd")


func test_runtime_error_is_seen_in_the_log() -> void:
	var watch = Watch.from_cmdline()
	if not watch.is_active():
		skip("no --error-log given (run through ./run_tests.sh)")
		return
	# The fixture's error is expected here; the runner forgives exactly this many.
	expected_script_errors = 1
	watch.mark()
	var c = Crashing.new()
	c.crash()
	assert_false(c.reached_end, "the error should abort the fixture method")
	var errs: Array[String] = watch.errors_since_mark()
	assert_eq(errs.size(), 1, "one SCRIPT ERROR expected, got %s" % str(errs))
	if errs.size() == 1:
		assert_true(errs[0].contains("this_method_does_not_exist"), errs[0])
		assert_true(errs[0].contains("crashing_fixture.gd"), "error should name its script: " + errs[0])


func test_clean_code_logs_no_errors() -> void:
	var watch = Watch.from_cmdline()
	if not watch.is_active():
		skip("no --error-log given (run through ./run_tests.sh)")
		return
	watch.mark()
	push_warning("runner self-test: warnings are not script errors")
	assert_eq(watch.errors_since_mark().size(), 0)
