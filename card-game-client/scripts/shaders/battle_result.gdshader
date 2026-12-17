shader_type canvas_item;
uniform bool victory = true;
void fragment() {
	if (victory) {
		float glow = 1.0-smoothstep(0.0,0.38,length(UV-vec2(0.5)));
		COLOR.rgb += vec3(0.52,0.25,0.03)*glow*(0.77+0.23*sin(TIME*3.0));
	} else {
		float ink = dot(COLOR.rgb,vec3(0.45,0.4,0.15));
		COLOR.rgb = ink*vec3(0.45,0.78,1.0);
	}
}
