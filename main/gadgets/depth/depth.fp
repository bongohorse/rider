#version 140
in lowp vec4 var_color;
in highp vec2 var_uv;
out vec4 out_color;
uniform lowp sampler2D tex0;
void main() {
    out_color=vec4(texture(tex0,var_uv).rgb*var_color.rgb*var_color.a,var_color.a);
}
