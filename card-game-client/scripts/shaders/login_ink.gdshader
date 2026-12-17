shader_type canvas_item;
void fragment() {
	float edge = smoothstep(0.2,0.74,length(UV-0.5));
	COLOR = vec4(0.012,0.045,0.06,0.78*smoothstep(0.4,1.0,UV.y)+0.12*edge);
}
