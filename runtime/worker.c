/* SWME native worker. Link only QuickJS core, no qjs-libc bindings or module loader.
 * Protocol: three kinds of length-prefixed UTF-8 packets. Host bootstrap, module
 * source, then state/input batches. stdout carries exactly one reply per batch. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <io.h>
#include <fcntl.h>
#include "quickjs.h"

static ULONGLONG deadline;
static int over_budget(JSRuntime *rt, void *p) { return GetTickCount64() >= deadline; }
static char *receive(uint32_t *n) {
    if (fread(n,1,4,stdin)!=4 || *n>16*1024*1024) return NULL;
    char *msg=malloc((size_t)*n+1);
    if (!msg) return NULL;
    if (fread(msg,1,*n,stdin)!=*n) { free(msg);return NULL; }
    msg[*n]=0;
    return msg;
}
static void send_frame(const char *str, uint32_t n) {
    if (fwrite(&n,1,4,stdout)!=4 || fwrite(str,1,n,stdout)!=n || fflush(stdout)) ExitProcess(1);
}
static void fail(const char *reason) { send_frame(reason,(uint32_t)strlen(reason));ExitProcess(2); }
static void check(JSContext *ctx,JSValue value) {
    if (!JS_IsException(value)) return;
    JSValue err=JS_GetException(ctx);
    const char *message=JS_ToCString(ctx,err);
    if (message) fprintf(stderr,"%.256s\n",message);
    fail("{\"error\":\"Script error or execution timeout\"}");
}
int main(void) {
    SetErrorMode(SEM_FAILCRITICALERRORS|SEM_NOGPFAULTERRORBOX);
    _setmode(_fileno(stdin),_O_BINARY);
    _setmode(_fileno(stdout),_O_BINARY);
    HANDLE job=CreateJobObjectW(NULL,NULL);
    if (!job) return 4;
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION lim={0};
    lim.BasicLimitInformation.LimitFlags=JOB_OBJECT_LIMIT_ACTIVE_PROCESS|JOB_OBJECT_LIMIT_PROCESS_MEMORY;
    lim.BasicLimitInformation.ActiveProcessLimit=1;
    lim.ProcessMemoryLimit=128u*1024*1024;
    if (!SetInformationJobObject(job,JobObjectExtendedLimitInformation,&lim,sizeof(lim))
        || !AssignProcessToJobObject(job,GetCurrentProcess())) return 4;
    JSRuntime *rt=JS_NewRuntime();
    if (!rt) return 3;
    JS_SetMemoryLimit(rt,48u*1024*1024);
    JS_SetMaxStackSize(rt,512*1024);
    JS_SetInterruptHandler(rt,over_budget,NULL);
    deadline=GetTickCount64()+2000;
    JSContext *ctx=JS_NewContext(rt);
    if (!ctx) return 3;
    uint32_t n;
    char *packet=receive(&n);
    if (!packet) return 1;
    JSValue dispatch=JS_Eval(ctx,packet,n,"host.js",JS_EVAL_TYPE_GLOBAL);
    free(packet);
    check(ctx,dispatch);
    packet=receive(&n);
    if (!packet) return 1;
    deadline=GetTickCount64()+350;
    JSValue init=JS_Eval(ctx,packet,n,"entry.js",JS_EVAL_TYPE_GLOBAL|JS_EVAL_FLAG_STRICT);
    free(packet);
    check(ctx,init);
    JS_FreeValue(ctx,init);
    while ((packet=receive(&n))) {
        deadline=GetTickCount64()+240;
        JSValue msg=JS_NewStringLen(ctx,packet,n);
        free(packet);
        JSValue answer=JS_Call(ctx,dispatch,JS_UNDEFINED,1,&msg);
        JS_FreeValue(ctx,msg);
        check(ctx,answer);
        size_t z=0;
        const char *bytes=JS_ToCStringLen(ctx,&z,answer);
        if (!bytes || z>2097152) fail("{\"error\":\"Frame limit\"}");
        send_frame(bytes,(uint32_t)z);
        JS_FreeCString(ctx,bytes);
        JS_FreeValue(ctx,answer);
        JSContext *pending=NULL;
        for(int i=0; i<64 && JS_ExecutePendingJob(rt,&pending)>0; i++) {}
    }
    return 0;
}
