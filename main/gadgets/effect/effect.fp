#version 140
in mediump vec2 var_uv;
in lowp vec4 var_color;
out vec4 out_color;
uniform lowp sampler2D tex0;
void main() {
    out_color=texture(tex0,var_uv)*var_color;
}
