shader_type canvas_item;

void fragment() {
	vec2 p = UV*2.0-1.0;
	COLOR = vec4(0.09,0.047,0.024,0.6*pow(max(0.0,1.0-dot(p,p)),2.0));
}
