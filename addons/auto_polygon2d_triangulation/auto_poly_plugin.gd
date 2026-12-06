@tool
extends EditorPlugin

var selected_polygon2d: Polygon2D
var previous_points := PackedVector2Array()
var _previous_polygon_id := 0
var _previous_internal_vertex_count := -1
var _polygon_2d_editor_panels: Array[Panel] = []

func _enter_tree() -> void:
	_polygon_2d_editor_panels = _get_polygon_2d_editor_panels()

func _process(_delta: float) -> void:
	if selected_polygon2d == null:
		return

	var polygon_id := selected_polygon2d.get_instance_id()
	var polygon_points := selected_polygon2d.polygon
	var internal_vertex_count := selected_polygon2d.internal_vertex_count
	if polygon_id == _previous_polygon_id \
	&& polygon_points == previous_points \
	&& internal_vertex_count == _previous_internal_vertex_count:
		return

	if triangulate_polygons(selected_polygon2d):
		_queue_redraw_panels(_polygon_2d_editor_panels)

	previous_points = polygon_points.duplicate()
	_previous_polygon_id = polygon_id
	_previous_internal_vertex_count = internal_vertex_count

func _handles(object: Object) -> bool:
	if object is Polygon2D:
		selected_polygon2d = object
		return true

	selected_polygon2d = null
	_previous_polygon_id = 0
	return false

func triangulate_polygons(polygon2d: Polygon2D) -> bool:
	var polygon_points := polygon2d.polygon
	var outer_vertex_count := polygon_points.size() - polygon2d.internal_vertex_count
	if outer_vertex_count < 3 || outer_vertex_count > polygon_points.size():
		return false

	var outer_polygon := polygon_points.slice(0, outer_vertex_count)
	var triangle_indices := Geometry2D.triangulate_polygon(outer_polygon)
	if triangle_indices.is_empty():
		push_warning("Could not triangulate Polygon2D '%s'." % polygon2d.name)
		return false

	var triangles: Array[PackedInt32Array] = []
	var used_vertices := PackedByteArray()
	used_vertices.resize(polygon_points.size())
	for index: int in range(0, triangle_indices.size(), 3):
		var triangle := PackedInt32Array([
			triangle_indices[index],
			triangle_indices[index + 1],
			triangle_indices[index + 2],
		])
		triangles.append(triangle)
		for vertex_index: int in triangle:
			used_vertices[vertex_index] = 1

	for vertex_index: int in range(polygon_points.size()):
		if used_vertices[vertex_index] == 1:
			continue
		if !_insert_vertex_into_triangulation(triangles, polygon_points, vertex_index):
			push_warning(
				"Could not insert vertex %d into Polygon2D '%s'." % [vertex_index, polygon2d.name]
			)
			return false

	polygon2d.polygons = triangles
	return true

func _insert_vertex_into_triangulation(
	triangles: Array[PackedInt32Array],
	points: PackedVector2Array,
	vertex_index: int
) -> bool:
	var point := points[vertex_index]
	for triangle_index: int in range(triangles.size()):
		var triangle := triangles[triangle_index]
		if !Geometry2D.point_is_inside_triangle(
			point,
			points[triangle[0]],
			points[triangle[1]],
			points[triangle[2]]
		):
			continue

		triangles.remove_at(triangle_index)
		triangles.append(PackedInt32Array([triangle[0], triangle[1], vertex_index]))
		triangles.append(PackedInt32Array([triangle[1], triangle[2], vertex_index]))
		triangles.append(PackedInt32Array([triangle[2], triangle[0], vertex_index]))
		return true

	return false

# Find the Panels associated with the Polygon2DEditor node.
func _get_polygon_2d_editor_panels() -> Array[Panel]:
	var panels: Array[Panel] = []
	# Find the editor
	for child: Node in get_editor_interface().get_base_control().find_children(
		"*", "Polygon2DEditor", true, false
	):
		# Note that this finds multiple panels as all of these nodes are nameless.
		panels.append_array(child.find_children("*", "Panel", true, false))
	return panels

func _queue_redraw_panels(panels: Array[Panel]) -> void:
	for panel: Panel in panels:
		if panel.is_visible_in_tree():
			panel.queue_redraw()
