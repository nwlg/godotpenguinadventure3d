shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 color_a : source_color = vec4(0.74, 0.55, 0.34, 1.0);
uniform vec4 color_b : source_color = vec4(0.92, 0.72, 0.46, 1.0);
uniform vec4 color_c : source_color = vec4(0.82, 0.62, 0.39, 1.0);
uniform vec4 color_border : source_color = vec4(1.0, 0.0, 0.0, 1.0);
uniform float stripe_scale : hint_range(1.0, 40.0) = 12.0;
uniform float border_width : hint_range(0.001, 0.1) = 0.02;
uniform float emission_strength : hint_range(0.0, 1.0) = 0.28;

void fragment() {
	bool on_border = UV.x < border_width || UV.x > 1.0 - border_width;

	vec4 col;
	if (on_border) {
		col = color_border;
	} else {
		float t = fract(UV.y * stripe_scale);
		if (t < 0.33) {
			col = color_a;
		} else if (t < 0.66) {
			col = color_b;
		} else {
			col = color_c;
		}
	}
	ALBEDO = col.rgb;
	EMISSION = col.rgb * emission_strength;
	ROUGHNESS = 0.25;
}
