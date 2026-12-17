shader_type canvas_item;
render_mode unshaded;

uniform vec4 crop = vec4(0.0,0.0,1.0,1.0);
uniform float phase = 0.0;
uniform float sweep : hint_range(0.0,1.0) = 1.0;
uniform float stride = 0.0;
uniform bool facing_left = false;

varying vec4 modulate_color;

void vertex() {
	modulate_color = COLOR;
}

void fragment() {
	vec2 uv = UV;
	float lift = 1.0 - uv.y;
	float breath = sin(TIME * 2.05 + phase);
	float hem = sin(TIME * 2.8 + uv.y * 12.0 + phase);
	float wind = smoothstep(0.38, 0.72, uv.y) * smoothstep(0.0, 0.18, lift);
	uv.x += (0.5 - uv.x) * breath * 0.016 * lift + wind * 0.009 * hem;
	uv.y += lift * (breath * 0.008 + stride * 0.026);
	if (facing_left) { uv.x = 1.0 - uv.x; }
	vec4 tex = texture(TEXTURE, crop.xy + uv * crop.zw);
	float diagonal = dot(uv,vec2(0.74,0.38)) - mix(-0.2,1.32,sweep);
	float band = exp(-diagonal*diagonal*140.0) + 0.55*exp(-diagonal*diagonal*1700.0);
	float metallic = smoothstep(0.12,0.72,dot(tex.rgb,vec3(0.3,0.58,0.12)));
	tex.rgb += vec3(1.0,0.74,0.27) * band * (0.28 + metallic) * sin(sweep*PI);
	COLOR = vec4(tex.rgb,tex.a) * modulate_color;
}
