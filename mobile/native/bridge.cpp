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
    for(int y=0;y<h;y++) for(int x=0;x<w;x++){
        int i=angle==90?(w-1-x)*stride+y:angle==180?(h-1-y)*stride+w-1-x:
            angle==270?x*stride+h-1-y:y*stride+x;
        int v=src[i];
        s->pixels[y*w+x]=full?v:std::clamp(((v-16)*255+109)/219,0,255);
    }
    float p[2];
    int status=gt_step(s->tracker,s->pixels.data(),w,seconds,p,p+1);
    if(status){p[0]/=w;p[1]/=h;env->SetFloatArrayRegion(xy,0,2,p);}
    return status;
}
