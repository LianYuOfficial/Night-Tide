extends Node
## 固定物理步长回归：渲染帧间隔不得直接改变世界时间。

const GameScript := preload("res://scripts/game.gd")

var failures := 0


func _ready() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	_expect(Engine.physics_ticks_per_second == 60, "项目物理频率固定为 60 Hz")
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.setup("shadow")
	game.set_process(false)
	game.set_physics_process(false)
	var initial := float(game.run.t)
	game._process(0.5)
	_expect(is_equal_approx(float(game.run.t), initial), "渲染回调不推进战斗模拟")
	for i in range(60):
		game._physics_process(1.0 / 60.0)
	_expect(absf(float(game.run.t) - initial - 1.0) < 0.0001, "60 个物理步严格推进 1 秒")
	game.state = "paused"
	var paused_at := float(game.run.t)
	game._physics_process(1.0 / 60.0)
	_expect(is_equal_approx(float(game.run.t), paused_at), "暂停状态不消耗物理步")
	game.stop()
	game.queue_free()
	await get_tree().process_frame
	print("SIMULATION TESTS: 4 checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
