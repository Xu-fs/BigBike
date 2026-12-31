shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
uniform float wind_strength : hint_range(0.0, 2.0) = 0.75;

void vertex() {
	float height = max(0.0, VERTEX.y - MODEL_MATRIX[3].y);
	float phase = MODEL_MATRIX[3].x * 0.13 + MODEL_MATRIX[3].z * 0.09;
	float gust = sin(TIME * 1.65 + phase) + 0.38 * sin(TIME * 3.0 + phase * 1.7);
	float flexibility = min(height * 0.021, 0.24) + min(height, 0.55) * 0.09;
	VERTEX.xz += vec2(0.86, 0.48) * gust * flexibility * wind_strength;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.89;
}
