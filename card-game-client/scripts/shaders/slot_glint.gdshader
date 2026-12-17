shader_type canvas_item;
void fragment() {
	float edge = smoothstep(0.33,0.48,max(abs(UV.x-0.5),abs(UV.y-0.5)));
	float shine = 1.0-smoothstep(0.0,0.17,abs(UV.x+0.5*UV.y-mod(TIME*0.68,2.7)));
	COLOR.rgb += vec3(0.68,0.46,0.13)*edge*shine;
}
