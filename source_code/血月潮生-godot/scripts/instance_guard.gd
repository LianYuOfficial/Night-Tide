extends Node
## 每用户单实例：原子创建锁目录，崩溃后按 PID 回收 stale lock。

const LOCK_DIRECTORY := "user://instance.lock"
const PID_FILE := "user://instance.lock/owner.pid"
const LOCK_TIMEOUT_SECONDS := 10.0
const LOCK_REFRESH_MS := 4000

var duplicate := false
var _owns_lock := false
var _last_refresh_ms := 0


func _ready() -> void:
	_acquire_lock()
	if duplicate:
		print("INSTANCE: another process is already running; this process will exit")
		get_tree().quit(23)
		return
	print("APP_START: Godot ", Engine.get_version_info().string, " | OS ", OS.get_name(), " | user:// ", ProjectSettings.globalize_path("user://"))


func _lock_pid() -> int:
	if not FileAccess.file_exists(PID_FILE):
		return 0
	var file := FileAccess.open(PID_FILE, FileAccess.READ)
	if file == null:
		return 0
	var pid := file.get_as_text().strip_edges().to_int()
	file.close()
	return pid


func _remove_stale_lock() -> void:
	if FileAccess.file_exists(PID_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PID_FILE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LOCK_DIRECTORY))


func _acquire_lock() -> void:
	var error := DirAccess.make_dir_absolute(ProjectSettings.globalize_path(LOCK_DIRECTORY))
	if error == ERR_ALREADY_EXISTS:
		var pid := _lock_pid()
		var running := pid > 0 and pid != OS.get_process_id() and OS.is_process_running(pid)
		var lock_age := Time.get_unix_time_from_system() - FileAccess.get_modified_time(PID_FILE)
		if running or lock_age < LOCK_TIMEOUT_SECONDS:
			duplicate = true
			return
		_remove_stale_lock()
		error = DirAccess.make_dir_absolute(ProjectSettings.globalize_path(LOCK_DIRECTORY))
	if error != OK:
		push_error("INSTANCE: cannot create instance lock, error %d" % error)
		return
	if not _write_owner():
		_remove_stale_lock()
		return
	_owns_lock = true
	_last_refresh_ms = Time.get_ticks_msec()


func _write_owner() -> bool:
	var file := FileAccess.open(PID_FILE, FileAccess.WRITE)
	if file == null:
		push_error("INSTANCE: cannot write instance owner PID")
		return false
	file.store_string(str(OS.get_process_id()))
	file.close()
	return true


func _process(_delta: float) -> void:
	if not _owns_lock or Time.get_ticks_msec() - _last_refresh_ms < LOCK_REFRESH_MS:
		return
	_last_refresh_ms = Time.get_ticks_msec()
	if _lock_pid() != OS.get_process_id():
		_owns_lock = false
		get_tree().quit(23)
		return
	_write_owner()


func _exit_tree() -> void:
	if _owns_lock and _lock_pid() == OS.get_process_id():
		_remove_stale_lock()
