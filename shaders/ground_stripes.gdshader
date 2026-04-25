shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 color_a : source_color = vec4(0.35, 0.62, 0.88, 1.0);
uniform vec4 color_b : source_color = vec4(0.62, 0.84, 0.98, 1.0);
uniform vec4 color_c : source_color = vec4(0.48, 0.74, 0.94, 1.0);
uniform vec4 color_border : source_color = vec4(1.0, 0.0, 0.0, 1.0);
uniform float stripe_scale : hint_range(1.0, 40.0) = 12.0;
uniform float border_width : hint_range(0.001, 0.1) = 0.02;

void fragment() {
	bool on_border = UV.x < border_width || UV.x > 1.0 - border_width
	              || UV.y < border_width || UV.y > 1.0 - border_width;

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
	ROUGHNESS = 0.25;
}
