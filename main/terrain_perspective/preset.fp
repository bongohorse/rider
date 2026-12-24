#version 140
// Level material preset: Surface, Band and Fill (docs/contracts/level-visuals.md). 128 px = 1 m.
// Textures are premultiplied. Image top is V = 1. Surface and Band clamp V, Fill repeats.
in lowp vec4 var_color;
in highp vec3 var_uv;
in highp vec4 var_side;
in lowp float var_flipped;
in lowp float var_loose;
in lowp float var_shading;
in mediump float var_light;
out vec4 frag_color;
uniform lowp sampler2D tex0; // Surface, 1 m across
uniform lowp sampler2D tex1; // Band, starts at the driving line, 1 m tall
uniform lowp sampler2D tex2; // Fill, 4 m x 4 m
uniform fs_uniforms { highp vec4 shade[8]; }; // what stands behind the road and shades it: x, y, half width in m, strength
const float SURFACE_FAR_EDGE=0.1875; // above image row 24 of 128 the art may fray
// The Fill repeats every 4 m. Broad lighter and darker areas lie over it. Loose soil also gets a second look, turned by
// 90 degrees, in patches of some ten metres: no row of the same stones across the picture. Bricks, plates and joints
// have a direction and stay as they are.
vec3 soil(vec2 p) {
    float broad=0.5+0.25*(sin(p.x*0.9-p.y*1.9)+sin(p.y*1.1+p.x*0.37+1.3));
    vec3 a=texture(tex2,p).rgb;
    vec3 b=texture(tex2,vec2(-p.y,p.x)+vec2(0.37,0.61)).rgb;
    float patch=var_loose*smoothstep(-0.12,0.12,sin(p.x*1.7+2.1*sin(p.y*1.3+0.7))+0.6*sin(p.y*2.3-p.x*0.6));
    return mix(a,b,patch)*mix(0.86,1.12,broad);
}
// The shadow of trees, bushes and rocks behind the road: strongest at the back edge, gone a little below the line.
// It leans to the right on its way to the front, away from the sun.
float shaded(vec2 at,float front) {
    float dark=0.0;
    // The crown breaks the light up: the edge is no clean line.
    float leaves=0.05*sin(at.x*7.0+front*5.0)+0.03*sin(at.x*19.0-front*9.0);
    for(int i=0;i<8;i++) {
        vec4 s=shade[i];
        if(s.w<=0.0) break;
        float d=(at.x-s.x-0.7*front)/s.z;
        if(abs(d)>1.1) continue;
        d+=leaves;
        // A road far above or below is not in this shadow.
        float reach=max(2.0,s.z);
        dark=max(dark,s.w*smoothstep(0.0,1.0,1.0-d*d-0.25*front*front)*(1.0-smoothstep(reach,1.4*reach,abs(at.y-s.y))));
    }
    return 1.0-dark;
}
void main() {
    // A run end or Surface that turned away from the camera is hidden, never drawn over a face in front of it.
    if((var_uv.z<0.5||var_uv.z>2.5)&&gl_FrontFacing==(var_flipped>0.5)) discard;
    vec3 fill=soil(var_side.zw);
    vec3 rgb;
    float alpha=1.0;
    if(var_uv.z<0.5) {
        vec4 surface=texture(tex0,vec2(var_uv.x,1.0-clamp(var_uv.y,0.0,1.0)));
        if(var_uv.y<SURFACE_FAR_EDGE) {
            // The far edge frays: what lies behind shows through.
            rgb=surface.rgb/max(surface.a,0.004);
            alpha=surface.a;
        } else {
            // The contact side stays solid, also for art with holes.
            rgb=surface.rgb+fill*(1.0-surface.a);
        }
    } else {
        float band_v=1.0-var_side.x*var_side.y;
        // Below its art the Band is empty at every mip: clamped V would repeat a row that averages in the art.
        vec4 band=texture(tex1,vec2(var_uv.x,band_v))*step(0.0,band_v);
        rgb=band.rgb+fill*(1.0-band.a);
    }
    // Straight output: the default render script blends with source alpha. Vertex alpha hides a section.
    float light=var_light;
    if(var_uv.z>0.5&&var_uv.z<2.5) {
        // The light fades below the line and the body darkens further down.
        float drop=var_side.x;
        light=mix(1.0,light,exp(-drop/2.5))*mix(1.0,mix(0.7,1.0,exp(-drop/5.0)),var_shading);
    }
    float front=var_uv.z<0.5?clamp(var_uv.y,0.0,1.0):1.0+2.0*var_side.x; // 0 at the back edge, 1 at the line, 3 a metre below
    if(var_uv.z<2.5&&front<2.2&&shade[0].w>0.0) light*=shaded(var_side.zw*4.0,front);
    frag_color=vec4(rgb*var_color.rgb*light,alpha*var_color.a);
}
