#include "Artwork.h"
#include <math.h>
#include <string.h>
#include <stdlib.h>

typedef struct { double r, g, b, a; } Ink;
static const Ink white = {255,255,255,1}, black = {0,0,0,1};
static inline double clamp(double x) {return x <= 0 ? 0 : x >= 1 ? 1 : x;}
static inline double smooth(double x) {x=clamp(x);return x*x*(3-2*x);}
static inline double max2(double a, double b) {return a>b?a:b;}
static inline Ink color(uint32_t rgb) { return (Ink){rgb>>16,(rgb>>8)&255,rgb&255,1}; }
static inline Ink tint(Ink c, Ink b, double k) {
    return (Ink){c.r+(b.r-c.r)*k, c.g+(b.g-c.g)*k, c.b+(b.b-c.b)*k, c.a};
}
static inline Ink cover(Ink under, Ink top, double opacity) {
    double a=clamp(top.a*opacity);
    if (a>=1) return top;
    if (a<=0) return under;
    double result=a+(1-a)*under.a;
    Ink c=tint(under,top,a/result); c.a=result; return c;
}
static inline double rect(double x,double y,double x1,double y1,double x2,double y2,double r){
    double a=max2(x1-x,x-x2)+r, b=max2(y1-y,y-y2)+r;
    if (a>0 && b>0) return sqrt(a*a+b*b)-r;
    return max2(a,b)-r;
}
static inline double edge(double d,double px) {return clamp(.5-d/px);}
static inline double noise(int x,int y) {
    unsigned n=(unsigned)x*1299827u+(unsigned)y*917541u;
    n=(n^(n>>16))*0x7feb352du; n=(n^(n>>15))*0x846ca68bu;
    return ((n^(n>>16))&255)/255.-.5;
}
static inline void pixel(uint8_t *out,Ink c) {
    out[0]=(uint8_t)(clamp(c.r/255.)*255+.5);
    out[1]=(uint8_t)(clamp(c.g/255.)*255+.5);
    out[2]=(uint8_t)(clamp(c.b/255.)*255+.5);
    out[3]=(uint8_t)(clamp(c.a)*255+.5);
}
// Coordinates use a 512-unit canvas. A recessed tab, paper edge and raised
// front face all inherit the selected hue, including very light/dark colors.
static Ink folder(double x,double y,double px,Ink base,double grain) {
    Ink ink={0};
    if (x<0 || x>512 || y<30 || y>497) return ink;
    double shadow=rect(x,y,44,370,468,455,36);
    if (shadow<34) {
        ink=cover(ink,color(0x111026),.22*smooth((34-shadow)/51));
        ink=cover(ink,color(0x100e25),.15*smooth((13-shadow)/23));
    }
    double rise=clamp((x-164)/73);
    double tab=58+41*(rise<.25?2.666667*rise*rise:rise>.75?1-2.666667*(1-rise)*(1-rise):(rise-.125)*1.333333);
    double db=rect(x,y,30,tab,482,445,34);
    if(db<px) {
        double v=clamp((y-tab)/108);
        Ink back=tint(tint(base,black,.13+.35*v),white,.11*(1-v));
        back=tint(back,black,.20*edge(-db-2,px));
        back=tint(back,white,.28*edge(-db-5,px)*edge(db+2,px));
        ink=cover(ink,back,edge(db,px));
    }
    double dp=rect(x,y,45,133,467,407,22);
    if(dp<px) {
        Ink paper=tint(white,base,.035+.26*smooth((y-135)/30));
        paper=tint(paper,black,.16*smooth((y-137)/26));
        ink=cover(ink,paper,edge(dp,px));
    }
    double inset=clamp((y-160)/296)*7;
    double df=rect(x,y,22+inset,153,490-inset,455,34);
    if(df<px) {
        double t=clamp((y-153)/302);
        double light=.36*pow(1-t,2.25)+.052*(1-x/512.)*(1-t);
        Ink face=tint(base,white,light);
        face=tint(face,black,.115*t*t);
        face=tint(face,white,.08*smooth((t-.84)/.16));
        // Fine material texture, inner bevel and lower lip.
        face.r+=grain*3; face.g+=grain*3; face.b+=grain*3;
        face=tint(face,white,.33*edge(-df-4.2,px)*edge(df+1.3,px)*(1-.6*t));
        face=tint(face,black,(.11+.15*t)*edge(-df-1.4-2.2*t,px));
        ink=cover(ink,face,edge(df,px));
    }
    return ink;
}
void drawFolder(uint8_t *buffer,int width,uint32_t rgb) {
    const double px=512./width; Ink base=color(rgb);
    for(int y=0;y<width;y++) for(int x=0;x<width;x++)
        pixel(buffer+4*(y*width+x),folder((x+.5)*px,(y+.5)*px,px,base,noise(x,y)));
}
static Ink appPixel(double x,double y,double px,double grain) {
    double u=(x-256)/206, v=(y-256)/206;
    double a=u*u,b=v*v;
    double d=206*(pow(a*a+b*b,.25)-1);
    double sy=(y-267)/206;
    double ds=206*(pow(a*a+sy*sy*sy*sy,.25)-1);
    Ink result=cover((Ink){0},color(0x14102d),.31*smooth((21-ds)/35));
    if (d>px) return result;
    Ink tile=tint(white,color(0xbfbee1),clamp(.15+.36*v+.1*u));
    tile=tint(tile,white,.70*edge(-d-4,px));
    tile=tint(tile,black,.16*edge(-d-1.2,px));
    const int colors[]={0xff6755,0xffba2d,0x3ddac3,0x6259ed};
    for(int i=0;i<4;i++){
        double rad=(i-1.5)*.24, c=cos(rad), s=sin(rad);
        double xx=x-256-28*(i-1.5), yy=y-257-13*(i-1.5);
        double tx=(xx*c+yy*s)/.536+256, ty=(-xx*s+yy*c)/.536+256;
        double shade=rect(tx,ty,17,82,488,462,49);
        tile=cover(tile,color(0x24164e),.32*smooth((32-shade)/55));
        tile=cover(tile,folder(tx,ty,px/.536,color(colors[i]),grain),1);
    }
    return cover(result,tile,edge(d,px));
}
void drawAppIcon(uint8_t *buffer,int width) {
    const double px=512./width;
    for(int y=0;y<width;y++) for(int x=0;x<width;x++)
        pixel(buffer+4*(y*width+x),appPixel((x+.5)*px,(y+.5)*px,px,noise(x,y)));
}
int parseColor(const char *text, uint32_t *value) {
    if (!text || !value) return 0;
    if (*text=='#') ++text;
    if (strlen(text)!=6) return 0;
    uint32_t c=0;
    for(int i=0;i<6;i++){
        char b=text[i];
        int v=(b>='0'&&b<='9') ? b-'0' : (b>='a'&&b<='f') ? b-'a'+10 : (b>='A'&&b<='F') ? b-'A'+10 : -1;
        if(v<0) return 0;
        c=(c<<4)|(unsigned)v;
    }
    *value=c;
    return 1;
}
