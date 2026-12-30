#include <jni.h>
#include <algorithm>
#include <vector>
#include "../../tracking/tracker.h"

struct Session {
    int w,h;
    GTTracker* tracker;
    std::vector<unsigned char> pixels;
    Session(int width,int height):w(width),h(height),tracker(gt_create(w,h)),pixels(w*h){}
    ~Session(){gt_destroy(tracker);}
};
struct Plane {
    Session* session;
    const unsigned char* src;
    int stride, angle;
    bool full;
    static void fill(void* ctx, int left, int top, int right, int bottom) {
        const auto& p=*static_cast<Plane*>(ctx);
        const int w=p.session->w, h=p.session->h;
        const int step=p.angle==90 ? -p.stride : p.angle==270 ? p.stride : p.angle==180 ? -1 : 1;
        for (int y=top; y<bottom; ++y) {
            const int base=p.angle==90 ? (w-1)*p.stride+y : p.angle==180 ? (h-1-y)*p.stride+w-1 :
                           p.angle==270 ? h-1-y : y*p.stride;
            auto* dst=p.session->pixels.data()+y*w;
            for (int x=left; x<right; ++x) {
                const int v=p.src[base+x*step];
                dst[x]=p.full ? v : std::clamp(((v-16)*255+109)/219,0,255);
            }
        }
    }
};
#define API(name) extern "C" JNIEXPORT name
API(jlong) JNICALL Java_com_jaylooloomi_fairway_MainActivity_openTrack(JNIEnv*,jobject,jint w,jint h){
    if(w<128 || h<w || h>4096 || w>2160) return 0;
    try {
        auto s=new Session(w,h);
        if(s->tracker) return reinterpret_cast<jlong>(s);
        delete s;
    } catch(...) {}
    return 0;
}
API(void) JNICALL Java_com_jaylooloomi_fairway_MainActivity_closeTrack(JNIEnv*,jobject,jlong handle){
    delete reinterpret_cast<Session*>(handle);
}
API(jint) JNICALL Java_com_jaylooloomi_fairway_MainActivity_frame(JNIEnv* env,jobject,jlong handle,
    jobject buf,jint stride,jint angle,jboolean full,jdouble seconds,jfloatArray xy){
    auto s=reinterpret_cast<Session*>(handle);
    auto src=static_cast<unsigned char*>(env->GetDirectBufferAddress(buf));
    int w=s->w,h=s->h,cols=angle%180?h:w,rows=angle%180?w:h;
    if(!src || stride<cols || stride>65536 || env->GetDirectBufferCapacity(buf)<(rows-1)*stride+cols) return -1;
    Plane plane{s,src,stride,angle,full!=0};
    float p[2];
    int status=full && angle==0
        ? gt_step(s->tracker,src,stride,seconds,p,p+1)
        : gt_step_lazy(s->tracker,s->pixels.data(),w,seconds,p,p+1,Plane::fill,&plane);
    if(status){p[0]/=w;p[1]/=h;env->SetFloatArrayRegion(xy,0,2,p);}
    return status;
}
