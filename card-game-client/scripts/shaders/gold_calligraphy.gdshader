shader_type canvas_item;
render_mode unshaded;
uniform vec2 extent = vec2(500.0,160.0);
uniform float sweep = 0.0;
uniform bool auto_sweep = false;
uniform bool crimson = false;
varying vec2 local_uv;
void vertex() {
	local_uv = VERTEX / extent;
}
void fragment() {
	// Use label-local coordinates rather than font atlas UVs. Keep the outline and the shadow intact.
	if (COLOR.g > 0.65 && COLOR.b > 0.6) {
		float y = clamp((local_uv.y-0.21)/0.58,0.0,1.0);
		vec3 light = vec3(1.0,0.96078,0.75294);
		vec3 gold = vec3(0.90196,0.65882,0.14510);
		vec3 bronze = crimson ? vec3(0.79,0.075,0.015) : vec3(0.48627,0.26275,0.03137);
		vec3 metal = mix(mix(light,gold,smoothstep(0.0,0.5,y)),bronze,smoothstep(0.5,1.0,y));
		float progress = auto_sweep ? mod(TIME*0.72,2.6)-0.25 : sweep;
		float gleam = 1.0-smoothstep(0.0,0.095,abs(local_uv.x+y*0.13-progress));
		metal += vec3(0.35,0.27,0.12)*(1.0-smoothstep(0.0,0.065,abs(y-0.57)));
		COLOR.rgb = mix(metal,light,gleam*0.9);
	}
}
