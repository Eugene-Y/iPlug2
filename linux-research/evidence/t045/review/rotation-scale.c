// For which whole-degree rotations (IGraphics: double cos/sin cast to float) does nanovg's average scale fall
// below 1, so that fontstash's truncated size key turns 14 px into 13.9 px? cc rotation-scale.c -lm
#include <stdio.h>
#include <math.h>
static float avg(float*t){float sx=sqrtf(t[0]*t[0]+t[2]*t[2]);float sy=sqrtf(t[1]*t[1]+t[3]*t[3]);return (sx+sy)*0.5f;}
int main(){ int n=0,low=0; for(int deg=-180;deg<=180;deg++){ double r=deg*M_PI/180.0; float t[4]={(float)cos(r),(float)sin(r),(float)-sin(r),(float)cos(r)}; float s=avg(t); n++; if((short)(14*s*10.f)<140){low++; printf("%d ",deg);} } printf("\nIGraphics-style double rotation, whole degrees: %d of %d angles give a 13.9 px key for 14 px\n",low,n);}
