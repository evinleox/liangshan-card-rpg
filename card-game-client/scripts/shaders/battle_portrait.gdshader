shader_type canvas_item;
uniform bool fallen = false;
uniform float glow = 0.0;
void fragment() {
	if (fallen) {
		COLOR.rgb = vec3(dot(COLOR.rgb,vec3(0.299,0.587,0.114))*0.62);
	} else {
		COLOR.rgb += glow*vec3(0.36,0.24,0.07);
	}
}
