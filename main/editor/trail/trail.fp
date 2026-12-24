#version 140
in lowp vec4 var_color;
in mediump vec3 var_place;
in lowp float var_alpha;
out vec4 out_color;
void main() {
    // Distance from the middle of the line or dot, in pixels: a dark rim around the color reads on sky and ground.
    float d=length(var_place.xy);
    float half_width=var_place.z;
    float inside=clamp(half_width+0.5-d,0.0,1.0);
    float rim=clamp(d-(half_width-1.5),0.0,1.0);
    float hole=var_color.a*clamp(half_width*0.45+0.5-d,0.0,1.0);
    vec3 rgb=mix(var_color.rgb,vec3(0.05,0.09,0.14),max(rim,hole));
    float alpha=inside*var_alpha;
    out_color=vec4(rgb*alpha,alpha);
}
