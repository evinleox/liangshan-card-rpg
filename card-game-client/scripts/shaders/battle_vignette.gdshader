shader_type canvas_item;
void fragment() {
	COLOR *= vec4(0.015,0.018,0.022,0.50+0.42*smoothstep(0.12,0.68,length(UV-0.5)));
}
