#ifdef NDEBUG
#undef NDEBUG
#endif
#include "Artwork.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(void) {
    uint32_t rgb=0;
    assert(parseColor("#7b11D9",&rgb) && rgb==0x7b11d9);
    assert(parseColor("000000",&rgb) && rgb==0);
    assert(parseColor("FffffF",&rgb) && rgb==0xffffff);
    const char *bad[]={"","#","00","12zz34","1234567"," 12345","#12345","12345#", "##fffff"};
    for (size_t k=0;k<sizeof(bad)/sizeof(*bad);k++) assert(!parseColor(bad[k],&rgb) && rgb==0xffffff);
    assert(!parseColor(NULL,&rgb) && !parseColor("c0ffee",NULL));
    char s[8];
    for (uint32_t c=0;c<=0xffffff;c+=113) {
        snprintf(s,sizeof(s),"#%06X",c); assert(parseColor(s,&rgb) && rgb==c);
    }
    int sizes[]={16,32,64,128,256,448,512,1024};
    for (unsigned k=0;k<sizeof(sizes)/sizeof(*sizes);k++) {
        int n=sizes[k],p=4*(n*n/2+n/2);
        size_t length=(size_t)n*n*4;
        uint8_t *a=malloc(length), *b=malloc(length);
        drawFolder(a,n,0xf13311); drawFolder(b,n,0x1122ee);
        assert(!a[3] && !b[length-1] && a[p+3]==255 && b[p+3]==255);
        assert(a[p]>a[p+2]+100 && b[p+2]>b[p]+100);
        for (size_t j=3;j<length;j+=4) assert(a[j]==b[j]);
        drawFolder(b,n,0xf13311); assert(!memcmp(a,b,length));
        drawAppIcon(b,n); assert(b[3]==0 && b[p+3]==255);
        free(a); free(b);
    }
    puts("Color parsing, opacity, gradients, hue response and repeatability passed for eight sizes.");
    return 0;
}
