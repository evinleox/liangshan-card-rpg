shader_type canvas_item;
render_mode unshaded;
uniform float shade;
uniform float phase;
uniform float side;
uniform float aspect;

void fragment() {
	vec2 p = UV-0.5;
	p.x *= side;
	float y = p.y+p.x*0.18;
	float edge = abs(y);
	float width = 0.258*smoothstep(0.0,0.14,phase);
	float band = 1.0-smoothstep(width,width+0.006,edge);
	float row = floor(y*380.0);
	float seed = fract(sin(row*17.37)*4375.54);
	float dash = fract(p.x*aspect*(0.9+seed)-phase*4.0+seed*18.0);
	float streak = smoothstep(0.55,1.0,dash)*pow(seed,5.0);
	vec3 ink = mix(vec3(0.018,0.043,0.055),vec3(0.34,0.024,0.014),smoothstep(0.0,0.55,abs(p.x)));
	ink += vec3(0.92,0.54,0.22)*streak*smoothstep(0.06,0.46,abs(p.x));
	float dist = abs(edge-width);
	float gleam = pow(max(0.0,cos(6.28*(p.x+0.6-phase*1.6))),8.0);
	vec3 trim = mix(vec3(0.86,0.17,0.035),vec3(1.0,0.86,0.39),0.38+0.62*gleam);
	float rim = 1.0-smoothstep(0.002,0.005,dist);
	ink = mix(ink*band,trim,rim)+trim*exp(-dist*80.0)*(0.42+gleam);
	COLOR *= vec4(ink, max(shade,max(band*0.98,exp(-dist*70.0))));
}
