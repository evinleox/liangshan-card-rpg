shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
void fragment() {
	float r = length(UV*2.0-1.0);
	ALBEDO = vec3(0.025,0.014,0.01);
	ALPHA = 0.62*(1.0-smoothstep(0.14,1.0,r));
}
