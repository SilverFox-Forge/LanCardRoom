shader_type canvas_item;

void fragment() {
	float x = UV.x - 0.5;
	float rail_edge = 0.889 + 2.4 * x * x;
	vec4 board = texture(TEXTURE, UV);
	float coverage = smoothstep(rail_edge - 0.002, rail_edge + 0.002, UV.y);
	COLOR = vec4(board.rgb, board.a * coverage);
}
