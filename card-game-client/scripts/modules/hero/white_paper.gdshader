shader_type canvas_item;

// Apply only to opaque white-backed illustrations. Leave the halo and UI draws alone.
float paper(vec4 sample_color) {
	return min(min(sample_color.r, sample_color.g), sample_color.b) * sample_color.a;
}

void fragment() {
	if (TEXTURE_PIXEL_SIZE.x < 0.5 && TEXTURE_PIXEL_SIZE.y < 0.5) {
		float corners = min(paper(texture(TEXTURE, vec2(0.01))), paper(texture(TEXTURE, vec2(0.99))));
		corners = min(corners, paper(texture(TEXTURE, vec2(0.01, 0.99))));
		corners = min(corners, paper(texture(TEXTURE, vec2(0.99, 0.01))));
		if (corners > 0.965) {
			COLOR.a *= 1.0 - smoothstep(0.90, 0.99, paper(COLOR));
		}
	}
}
