#include <jni.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "quickjs.h"
#include "vorbis/vorbisenc.h"
#define API(ret,func) JNIEXPORT ret JNICALL Java_studio_swme_RuntimeBridge_##func
typedef struct { JSRuntime *rt; JSContext *ctx; JSValue dispatch; int64_t until; } Panel;
static int64_t millis(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec*1000LL+t.tv_nsec/1000000;}
static int timeout(JSRuntime *rt,void *p){return millis()>=((Panel*)p)->until;}
static char *copy_utf8(JNIEnv *e,jbyteArray data,jsize *n) {
    *n=(*e)->GetArrayLength(e,data);
    if(*n<=0||*n>16777216)return NULL;
    char *p=malloc(*n+1);
    if(!p)return NULL;
    (*e)->GetByteArrayRegion(e,data,0,*n,(jbyte*)p);
    p[*n]=0;return p;
}
static jbyteArray result(JNIEnv *e,const void *p,int n){
    jbyteArray out=(*e)->NewByteArray(e,n);
    if(out)(*e)->SetByteArrayRegion(e,out,0,n,(const jbyte*)p);
    return out;
}
static void destroy(Panel *p){
    if(p->ctx){JS_FreeValue(p->ctx,p->dispatch);JS_FreeContext(p->ctx);}
    if(p->rt)JS_FreeRuntime(p->rt);
    free(p);
}
API(jlong,init)(JNIEnv *e,jclass cls,jbyteArray bootstrap,jbyteArray source){
    Panel *p=calloc(1,sizeof(*p));if(!p)return 0;
    p->dispatch=JS_UNDEFINED;
    if(!(p->rt=JS_NewRuntime()))goto bad;
    JS_SetMemoryLimit(p->rt,32*1024*1024);JS_SetMaxStackSize(p->rt,320*1024);
    JS_SetInterruptHandler(p->rt,timeout,p);p->until=millis()+1800;
    if(!(p->ctx=JS_NewContext(p->rt)))goto bad;
    jsize n;char *s=copy_utf8(e,bootstrap,&n); if(!s)goto bad;
    p->dispatch=JS_Eval(p->ctx,s,n,"bridge.js",JS_EVAL_TYPE_GLOBAL);
    free(s);if(!JS_IsFunction(p->ctx,p->dispatch))goto bad;
    s=copy_utf8(e,source,&n);if(!s)goto bad;
    p->until=millis()+450;
    JSValue v=JS_Eval(p->ctx,s,n,"main.js",JS_EVAL_TYPE_GLOBAL|JS_EVAL_FLAG_STRICT);
    free(s);if(JS_IsException(v))goto bad;
    JS_FreeValue(p->ctx,v);return (jlong)(uintptr_t)p;
bad:destroy(p);return 0;
}
API(jbyteArray,step)(JNIEnv *e,jclass cls,jlong id,jbyteArray message){
    Panel *p=(Panel*)(uintptr_t)id;
    jsize n;char *s=copy_utf8(e,message,&n);if(!s)return NULL;
    p->until=millis()+360;
    JSValue msg=JS_NewStringLen(p->ctx,s,n);free(s);
    if(JS_IsException(msg))return NULL;
    JSValue v=JS_Call(p->ctx,p->dispatch,JS_UNDEFINED,1,&msg);
    JS_FreeValue(p->ctx,msg);if(JS_IsException(v))return NULL;
    size_t len; const char *buf=JS_ToCStringLen(p->ctx,&len,v);
    jbyteArray out=buf && len<=2097152 ? result(e,buf,(int)len):NULL;
    if(buf)JS_FreeCString(p->ctx,buf);JS_FreeValue(p->ctx,v);
    JSContext *pending=NULL;
    for(int i=0;i<64&&JS_ExecutePendingJob(p->rt,&pending)>0;i++){}
    return out;
}
API(void,release)(JNIEnv *e,jclass cls,jlong id){if(id)destroy((Panel*)(uintptr_t)id);}
typedef struct {
    vorbis_info vi; vorbis_comment vc; vorbis_dsp_state vd; vorbis_block vb; ogg_stream_state os;
    char *buf;size_t len,capacity;int invalid;
} Audio;
static void page(Audio *a,ogg_page *pg){
    size_t n=pg->header_len+pg->body_len;
    if(a->invalid||n>1048576||a->len+n>67108864){a->invalid=1;return;}
    if(a->len+n>a->capacity){
        a->capacity=(a->len+n)*3/2+2048;
        char *q=realloc(a->buf,a->capacity);if(!q){a->invalid=1;return;}a->buf=q;
    }
    memcpy(a->buf+a->len,pg->header,pg->header_len);a->len+=pg->header_len;
    memcpy(a->buf+a->len,pg->body,pg->body_len);a->len+=pg->body_len;
}
static void dispose(Audio *a){
    ogg_stream_clear(&a->os);vorbis_block_clear(&a->vb);vorbis_dsp_clear(&a->vd);
    vorbis_comment_clear(&a->vc);vorbis_info_clear(&a->vi);free(a->buf);free(a);
}
API(jlong,encoder)(JNIEnv *e,jclass cls,jint rate){
    if(rate<16000||rate>96000)return 0;
    Audio *a=calloc(1,sizeof(Audio));if(!a)return 0;
    vorbis_info_init(&a->vi);vorbis_comment_init(&a->vc);
    if(vorbis_encode_init_vbr(&a->vi,2,rate,0.60f)||vorbis_analysis_init(&a->vd,&a->vi)||vorbis_block_init(&a->vd,&a->vb)||ogg_stream_init(&a->os,0x53574d45))goto bad;
    ogg_packet h,t,b;ogg_page pg;
    if(vorbis_analysis_headerout(&a->vd,&a->vc,&h,&t,&b))goto bad;
    ogg_stream_packetin(&a->os,&h);ogg_stream_packetin(&a->os,&t);ogg_stream_packetin(&a->os,&b);
    while(ogg_stream_flush(&a->os,&pg))page(a,&pg);
    return (jlong)(uintptr_t)a;
bad:dispose(a);return 0;
}
static void encode(Audio *a,int n){
    ogg_page pg;ogg_packet op;
    vorbis_analysis_wrote(&a->vd,n);
    while(vorbis_analysis_blockout(&a->vd,&a->vb)==1){
        vorbis_analysis(&a->vb,NULL);vorbis_bitrate_addblock(&a->vb);
        while(vorbis_bitrate_flushpacket(&a->vd,&op)){
            ogg_stream_packetin(&a->os,&op);
            while(ogg_stream_pageout(&a->os,&pg))page(a,&pg);
        }
    }
    if(!n)while(ogg_stream_flush(&a->os,&pg))page(a,&pg);
}
API(jboolean,feed)(JNIEnv *e,jclass cls,jlong id,jbyteArray data){
    Audio *a=(Audio*)(uintptr_t)id;
    int len=(*e)->GetArrayLength(e,data);
    if(!a||len<=0||len>32768||len%8)return JNI_FALSE;
    float pcm[8192];(*e)->GetByteArrayRegion(e,data,0,len,(jbyte*)pcm);
    float **ch=vorbis_analysis_buffer(&a->vd,len/8);
    for(int j=0;j<len/8;j++){ch[0][j]=pcm[j*2];ch[1][j]=pcm[j*2+1];}
    encode(a,len/8);return !a->invalid;
}
API(jbyteArray,finish)(JNIEnv *e,jclass cls,jlong id,jboolean abort){
    Audio *a=(Audio*)(uintptr_t)id;if(!a)return NULL;
    if(!abort)encode(a,0);
    jbyteArray out=(!abort&&!a->invalid)? result(e,a->buf,(int)a->len):NULL;
    dispose(a);return out;
}
