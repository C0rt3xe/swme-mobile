/* Binary stdin: u32 rate and pairs of float32 channel samples in counted blocks.
 * One bounded Ogg Vorbis stream is returned only after a clean end-of-input. */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <stdlib.h>
#include <io.h>
#include <fcntl.h>
#include "vorbis/vorbisenc.h"
static unsigned char *output;
static uint32_t used=0,capacity=0;
static void store(const unsigned char *buf,long n) {
    if(n<0 || n>1000000 || used+n>110*1024*1024)exit(2);
    if(used+n>capacity) {
        capacity=(used+n)*3/2+4096;
        output=realloc(output,capacity);
        if (!output)exit(2);
    }
    memcpy(output+used,buf,n);
    used+=n;
}
static void page(ogg_page *p) {store(p->header,p->header_len);store(p->body,p->body_len);}
int main(void) {
    _setmode(_fileno(stdin),_O_BINARY);
    _setmode(_fileno(stdout),_O_BINARY);
    uint32_t rate,n;
    if(fread(&rate,4,1,stdin)!=1 || rate<16000 || rate>96000) return 1;
    vorbis_info vi;
    vorbis_comment vc;
    vorbis_dsp_state vd;
    vorbis_block vb;
    ogg_stream_state os;
    ogg_page og;
    ogg_packet op,header,tags,books;
    vorbis_info_init(&vi);
    if(vorbis_encode_init_vbr(&vi,2,rate,0.60f))return 1;
    vorbis_comment_init(&vc);
    vorbis_comment_add_tag(&vc,"ENCODER","SWME 2.0");
    if(vorbis_analysis_init(&vd,&vi)||vorbis_block_init(&vd,&vb)||ogg_stream_init(&os,0x53574d45))return 2;
    if(vorbis_analysis_headerout(&vd,&vc,&header,&tags,&books))return 2;
    ogg_stream_packetin(&os,&header);
    ogg_stream_packetin(&os,&tags);
    ogg_stream_packetin(&os,&books);
    while(ogg_stream_flush(&os,&og)) page(&og);
    float pcm[8192];
    do {
        if(fread(&n,4,1,stdin)!=1||n>4096)return 3;
        if(n) {
            if(fread(pcm,8,n,stdin)!=n)return 4;
            float **in=vorbis_analysis_buffer(&vd,n);
            for(unsigned j=0;j<n;j++){in[0][j]=pcm[2*j];in[1][j]=pcm[2*j+1];}
        }
        vorbis_analysis_wrote(&vd,n);
        while(vorbis_analysis_blockout(&vd,&vb)==1){
            vorbis_analysis(&vb,NULL);
            vorbis_bitrate_addblock(&vb);
            while(vorbis_bitrate_flushpacket(&vd,&op)){
                ogg_stream_packetin(&os,&op);
                while(ogg_stream_pageout(&os,&og))page(&og);
            }
        }
    } while(n);
    while(ogg_stream_flush(&os,&og))page(&og);
    fwrite(&used,4,1,stdout);
    fwrite(output,1,used,stdout);
    return fflush(stdout)!=0;
}
