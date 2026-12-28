shader_type spatial;
render_mode shading_model_unlit, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D atlas_map : filter_nearest, repeat_disable;
uniform vec3 luma = vec3(0.299, 0.587, 0.114);
uniform vec3 gain = vec3(1.0);
uniform vec3 bias = vec3(0.0);

void fragment() {
    vec4 pixel = texture(atlas_map, UV);
    ALBEDO = dot(pixel.rgb, luma) * gain + bias + COLOR.rgb;
    ALPHA = pixel.a;
}
