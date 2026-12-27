class_name PaperFade
extends CanvasLayer
## A sheet of paper colour that fades in, runs `mid` while the screen is covered, and fades out. Frees itself.
## PaperFade.run(parent, mid, 0.5): total time. Less motion uses the same call; callers pass a short time.

var _rect: ColorRect


static func run(parent: Node, mid: Callable, total := 0.5) -> PaperFade:
	var f := PaperFade.new()
	f.layer = 40
	parent.add_child(f)
	f._start(mid, total)
	return f


func _start(mid: Callable, total: float) -> void:
	_rect = ColorRect.new()
	_rect.color = Studio.PAPER
	_rect.color.a = 0.0
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	var tw := create_tween()
	tw.tween_property(_rect, "color:a", 1.0, total * 0.4)
	tw.tween_callback(func() -> void:
		if mid.is_valid():
			mid.call())
	tw.tween_interval(total * 0.2)
	tw.tween_property(_rect, "color:a", 0.0, total * 0.4)
	tw.tween_callback(queue_free)
