shader_type canvas_item;

void fragment() {
	float r = length(UV-0.5);
	vec4 face = texture(TEXTURE,vec2(0.5,0.22)+(UV-0.5)*vec2(0.51,0.38));
	vec3 base = mix(vec3(0.09,0.19,0.18),face.rgb,face.a);
	vec3 rim = mix(vec3(0.62,0.37,0.13),vec3(1.0,0.88,0.57),1.0-UV.y);
	COLOR = vec4(mix(base,rim,smoothstep(0.449,0.461,r)),1.0-smoothstep(0.48,0.495,r));
}
