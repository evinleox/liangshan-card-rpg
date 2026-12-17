shader_type canvas_item;
uniform float pan;
uniform float zoom;
uniform float stretch;

void fragment() {
	// The street and shop facades share a plane. The distant hills drift more slowly.
	float y = (UV.y - 0.68) / (1.0 + (zoom - 1.0)*0.58) + 0.68;
	float depth = mix(0.54,1.0,smoothstep(0.02,0.56,y));
	float center = 0.5 + (pan-0.5)*(1.0-1.0/stretch)*depth;
	vec2 uv = vec2(center+(UV.x-0.5)/stretch,y);
	vec3 col = texture(TEXTURE,uv).rgb;
	vec2 d = (uv-vec2(0.223,0.55))*vec2(5.5,8.0);
	vec2 e = (uv-vec2(0.692,0.56))*vec2(6.0,9.0);
	float lamp = exp(-dot(d,d))*(0.87+0.13*sin(TIME*2.8)) + exp(-dot(e,e))*(0.89+0.11*sin(TIME*3.3));
	col += vec3(0.32,0.13,0.025)*lamp*pow(col.r,2.0);
	col *= 1.0 - 0.28*smoothstep(0.83,1.0,UV.y);
	COLOR = vec4(col,1.0);
}
