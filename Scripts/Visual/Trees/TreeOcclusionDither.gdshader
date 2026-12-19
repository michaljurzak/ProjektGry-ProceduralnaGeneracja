
shader_type canvas_item;
render_mode blend_mix;

uniform bool occlusion_enabled = false;
uniform int unit_count = 0;
uniform vec2 unit_positions[16];

uniform float occlusion_radius = 40.0;
uniform float feather_distance = 20.0;
uniform float max_transparency : hint_range(0.0, 0.8) = 0.5;

varying vec2 world_position;


// 4x4 Bayer ordered dithering.
float bayer4(vec2 pixel) {
	vec2 p = mod(floor(pixel), 4.0);

	float x = p.x;
	float y = p.y;

	if (y < 1.0) {
		if (x < 1.0) return 0.0 / 16.0;
		if (x < 2.0) return 8.0 / 16.0;
		if (x < 3.0) return 2.0 / 16.0;
		return 10.0 / 16.0;
	}
	else if (y < 2.0) {
		if (x < 1.0) return 12.0 / 16.0;
		if (x < 2.0) return 4.0 / 16.0;
		if (x < 3.0) return 14.0 / 16.0;
		return 6.0 / 16.0;
	}
	else if (y < 3.0) {
		if (x < 1.0) return 3.0 / 16.0;
		if (x < 2.0) return 11.0 / 16.0;
		if (x < 3.0) return 1.0 / 16.0;
		return 9.0 / 16.0;
	}
	else {
		if (x < 1.0) return 15.0 / 16.0;
		if (x < 2.0) return 7.0 / 16.0;
		if (x < 3.0) return 13.0 / 16.0;
		return 5.0 / 16.0;
	}
}


void vertex() {
	world_position = (
		MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)
	).xy;
}


void fragment() {
	vec4 tree_color = COLOR;

	if (occlusion_enabled && unit_count > 0) {
		float radius_squared = occlusion_radius * occlusion_radius;

		float inner_radius = max(
			0.0,
			occlusion_radius - feather_distance
		);

		float inner_radius_squared = inner_radius * inner_radius;

		float nearest_distance_squared = 1e20;

		// Compare squared distances to avoid repeated square roots.
		// Stop searching once a unit is inside the fully affected area.
		for (int i = 0; i < unit_count; i++) {
			vec2 difference = world_position - unit_positions[i];

			float distance_squared = dot(difference, difference);

			nearest_distance_squared = min(
				nearest_distance_squared,
				distance_squared
			);

			if (nearest_distance_squared <= inner_radius_squared) {
				break;
			}
		}

		if (nearest_distance_squared < radius_squared) {
			float nearest_distance = sqrt(nearest_distance_squared);

			float influence = 1.0;

			if (feather_distance > 0.001) {
				influence = 1.0 - smoothstep(
					inner_radius,
					occlusion_radius,
					nearest_distance
				);
			}

			float transparency = influence * max_transparency;
			float opacity = 1.0 - transparency;

			if (bayer4(FRAGCOORD.xy) >= opacity) {
				discard;
			}
		}
	}

	// Preserve the original texture color and modulation.
	COLOR = tree_color;
}
