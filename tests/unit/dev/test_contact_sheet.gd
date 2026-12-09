extends GutTest

const BLOB_SHEET: String = "res://src/dev/contact_sheet/examples/blob_sheet.tscn"
const BOXES_SHEET: String = "res://src/dev/contact_sheet/examples/boxes_sheet.tscn"
const BLOB_SOURCE: String = "res://src/dev/contact_sheet/examples/blob_source.gd"


func _instance(path: String) -> ContactSheet:
	var sheet: ContactSheet = (load(path) as PackedScene).instantiate() as ContactSheet
	add_child_autofree(sheet)
	return sheet


func test_builds_one_cell_per_seed() -> void:
	var sheet: ContactSheet = _instance(BLOB_SHEET)
	assert_eq(sheet.cells.size(), sheet.count)
	assert_eq(sheet.cells[0].name, &"Cell_0")
	assert_eq(sheet.cells[sheet.count - 1].name, StringName("Cell_%d" % (sheet.count - 1)))


func test_paging_moves_to_next_seeds() -> void:
	var sheet: ContactSheet = _instance(BLOB_SHEET)
	var next: InputEventAction = InputEventAction.new()
	next.action = &"ui_right"
	next.pressed = true
	sheet._unhandled_input(next)
	assert_eq(sheet.first_seed, sheet.count)
	assert_eq(sheet.cells[0].name, StringName("Cell_%d" % sheet.count))


func test_3d_cells_get_camera_light_and_environment() -> void:
	var sheet: ContactSheet = _instance(BOXES_SHEET)
	var cell: Control = sheet.cells[0]
	assert_eq(cell.find_children("*", "Camera3D", true, false).size(), 1)
	assert_eq(cell.find_children("*", "DirectionalLight3D", true, false).size(), 1)
	assert_eq(cell.find_children("*", "WorldEnvironment", true, false).size(), 1)


func test_example_generator_is_deterministic() -> void:
	var source: ContactSheetSource = (load(BLOB_SOURCE) as GDScript).new() as ContactSheetSource
	var first: Image = source.call("generate", 7)
	var again: Image = source.call("generate", 7)
	var other: Image = source.call("generate", 8)
	assert_eq(Golden.image_hex(first), Golden.image_hex(again))
	assert_ne(Golden.image_hex(first), Golden.image_hex(other))
