shader_type canvas_item;
render_mode unshaded;
uniform float softness : hint_range(0.0, 4.0) = 2.65;
void fragment() {
	vec2 pos = SCREEN_UV - vec2(0.45,0.52);
	float edge = smoothstep(0.065,0.41,abs(pos.x));
	float blur = 1.0-smoothstep(0.42,0.79,SCREEN_UV.y);
	float level = 0.4 + softness*blur + 0.5*edge;
	vec2 d = TEXTURE_PIXEL_SIZE*exp2(level)*0.6;
	vec3 scene = textureLod(TEXTURE,UV,level).rgb*0.4;
	scene += textureLod(TEXTURE,UV+d,level).rgb*0.15;
	scene += textureLod(TEXTURE,UV-d,level).rgb*0.15;
	scene += textureLod(TEXTURE,UV+vec2(d.x,-d.y),level).rgb*0.15;
	scene += textureLod(TEXTURE,UV+vec2(-d.x,d.y),level).rgb*0.15;
	float beam = exp(-pow(abs(pos.x)/(0.10+SCREEN_UV.y*0.13),2.0));
	float stone = exp(-length((pos-vec2(0.0,0.19))*vec2(6.0,13.0)));
	scene *= vec3(0.55,0.59,0.64);
	scene += vec3(1.0,0.72,0.34)*(0.18*beam+0.47*stone);
	float shade = max(edge*0.91,0.77*smoothstep(0.32,0.5,abs(pos.y)));
	COLOR = vec4(mix(scene,vec3(0.014,0.051,0.065),shade),1.0);
}
