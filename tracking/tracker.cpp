#include "tracker.h"
#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>
#include <new>
#include <vector>

namespace {
using Byte = unsigned char;
struct Spot {
    double x = 0, y = 0;
    int w = 0, h = 0, peak = 0, area = 0;
    double mass = 0;
};
double dist(const Spot& a, const Spot& b) {
    return std::hypot(a.x - b.x, a.y - b.y);
}
enum class Phase { Find, Ready, Flying, Pause };
}

struct GTTracker {
    int width, height;
    double scale;
    Phase phase = Phase::Find;
    double last = -1, since = -1, absent = -1, start = -1, seen = -1;
    Spot origin, ball;
    Byte edges[256]{};
    double noise=0;
    bool haveEdges=false;

    // Require a simultaneous change at both edges, relative to recent
    // frame noise. A club crossing one side must not suppress a shot.
    bool cut(const Byte* data,int stride) {
        double delta[2]{};
        for(int side=0;side<2;++side) for(int row=0;row<16;++row) {
            int y=(row*2+1)*height/32;
            int x=side?width-width/6:0;
            if(fill) fill(context,x,y,x+width/6,y+1);
            for(int col=0;col<8;++col) {
                auto& prev=edges[side*128+row*8+col];
                Byte value=data[y*stride+x+col*width/48];
                delta[side]+=std::min(12,std::abs(prev-value))/128.;
                prev=value;
            }
        }
        double change=std::min(delta[0],delta[1]);
        bool reset=haveEdges && change>std::max(1.45,noise*2.4);
        noise=haveEdges ? .85*noise+.15*change : 0;
        haveEdges=true;
        return reset;
    }
    double vx = 0, vy = 0;
    std::vector<Byte> background, mask;
    std::vector<int> work;
    std::vector<Spot> spots;
    GTFill fill = nullptr;
    void* context = nullptr;

    GTTracker(int w, int h) : width(w), height(h), scale(w/540.0),
        background(w*h), mask(w*h) {}

    // Extract 8-connected bright regions. In flight the weights are the
    // positive residual relative to the stationary scene, not absolute Y.
    void components(const Byte* image, int stride, int l, int t, int r, int b,
                    bool address) {
        spots.clear();
        l = std::max(0,l); t = std::max(0,t);
        r = std::min(width,r); b = std::min(height,b);
        if (l>=r || t>=b) return;
        if (fill) fill(context,l,t,r,b);
        for (int y=t; y<b; ++y) {
            const Byte* src = image+y*stride;
            Byte* row = mask.data()+y*width;
            const Byte* ref = background.data()+y*width;
            for (int x=l; x<r; ++x) {
                int diff = address ? src[x]-165 : src[x]-ref[x];
                // In glare a white ball may have fewer than 14 levels of
                // headroom above the background. Only relax the contrast
                // threshold after a confirmed launch, inside its motion gate.
                int threshold = address ? 15 : 14;
                if (phase == Phase::Flying)
                    threshold = std::clamp((255 - ref[x]) / 4, 4, 14);
                row[x] = diff >= threshold && src[x]>=65 ? diff : 0;
            }
        }
        for (int y=t; y<b; ++y) for (int x=l; x<r; ++x) {
            int i=y*width+x;
            if (!mask[i]) continue;
            work.clear();
            work.push_back(i);
            int left=x,right=x,bottom=y;
            Spot s;
            // A visited pixel is set to zero as soon as it is enqueued.
            auto add = [&](int j, int a, int c) {
                double weight = mask[j];
                s.mass+=weight; s.x+=weight*a; s.y+=weight*c;
                s.peak=std::max(s.peak,int(image[c*stride+a]));
                left=std::min(left,a); right=std::max(right,a);
                bottom=std::max(bottom,c);
                mask[j]=0;
            };
            add(i,x,y);
            for (size_t k=0;k<work.size();++k) {
                int a=work[k]%width, c=work[k]/width;
                for (int v=std::max(t,c-1);v<std::min(b,c+2);++v)
                    for (int u=std::max(l,a-1);u<std::min(r,a+2);++u) {
                        int j=v*width+u;
                        if (!mask[j]) continue;
                        add(j,u,v);
                        work.push_back(j);
                    }
            }
            s.x/=s.mass; s.y/=s.mass;
            s.w=right-left+1; s.h=bottom-y+1; s.area=int(work.size());
            spots.push_back(s);
        }
    }

    void find(const Byte* data, int stride, double time) {
        components(data,stride,.35*width,.55*height,.65*width,.91*height,true);
        double best=1e6;
        Spot candidate;
        for (auto& s:spots) {
            if (s.w<4*scale || s.h<4*scale || s.w>23*scale || s.h>23*scale ||
                s.w>1.55*s.h || s.h>1.6*s.w || s.area<.47*s.w*s.h ||
                s.peak<195 || s.x<.38*width || s.x>.62*width ||
                s.y<.58*height || s.y>.88*height) continue;
            double cost=std::abs(s.x-width*.5)/width+std::abs(s.y-height*.73)/height
                +.012*std::abs(s.w/scale-10)+.04*std::abs(s.w-s.h)/scale;
            if (cost<best) { candidate=s; best=cost; }
        }
        if (!candidate.area) { since=-1; return; }
        if (since<0 || dist(candidate,origin)>2*scale) {
            since=time;
            if (fill) fill(context,0,0,width,height);
            for (int y=0;y<height;++y)
                std::memcpy(background.data()+y*width,data+y*stride,width);
        }
        origin=candidate;
        if (time-since<.06) return;
        if (fill) fill(context,0,0,width,height);
        // The club can cross the sky while addressing. A single reference
        // frame leaves a bright ghost as it moves away. Combine two instants.
        for (int y=0;y<height;++y) {
            Byte* dst=background.data()+y*width;
            const Byte* src=data+y*stride;
            for(int x=0;x<width;++x) dst[x]=std::max(dst[x],src[x]);
        }
        phase=Phase::Ready;
        haveEdges=false;
        absent=-1;
    }

    bool occupied(const Byte* data, int stride) const {
        int r=std::max(1,origin.w/5);
        if (fill) fill(context,int(origin.x)-r,int(origin.y)-r,
                       int(origin.x)+r+1,int(origin.y)+r+1);
        int count=0;
        for(int y=int(origin.y)-r;y<=int(origin.y)+r;++y)
            for(int x=int(origin.x)-r;x<=int(origin.x)+r;++x)
                count+=data[y*stride+x]>175;
        return count*2>(2*r+1)*(2*r+1);
    }

    int observe(const Byte* data,int stride,double time) {
        bool launch=phase==Phase::Ready;
        if (launch) {
            bool changed=cut(data,stride);
            if (occupied(data,stride)) { absent=-1; return 0; }
            if (absent<0) {
                if (changed && time-since>1.) {
                    phase=Phase::Find; since=-1; return 0;
                }
                absent=time;
            }
            if (time-absent>.16) { phase=Phase::Find; since=-1; return 0; }
        } else if (time-seen>.115 || time-start>1.5) {
            phase=Phase::Pause; since=time; return 0;
        }
        double dt=launch?0:time-seen;
        // Apparent image velocity decreases as inverse depth squared.
        double horizon=.065+std::max(0.,seen-start);
        double travel=dt*horizon/(horizon+dt);
        double px=launch?origin.x:ball.x+vx*travel;
        double py=launch?origin.y:ball.y+vy*travel;
        double rx=launch?width*.33:scale*8+.23*std::abs(vy*travel)+.5*std::abs(vx*travel);
        double ry=launch?height*.56:scale*9+std::abs(vy*travel)*.68;
        if (!launch && seen==start) { ry=1.1*std::abs(vy*travel)+16*scale; rx=.55*ry; }
        components(data,stride,px-rx,py-ry,px+rx,launch?origin.y:py+ry,false);
        double best=1e9;
        Spot selected;
        for (auto& s:spots) {
            if (s.w>origin.w*1.75 || s.h>origin.h*2.8) continue;
            double dx=s.x-origin.x, dy=origin.y-s.y;
            if (dy<origin.h*.50 || std::abs(dx)>.78*dy+origin.w) continue;
            double cost;
            if (launch) {
                if (s.peak<182 || s.mass<220*scale*scale || s.area<3*scale*scale)
                    continue;
                cost=std::abs(dx)/dy+.001*dy/scale-std::log(s.mass)*.35;
            } else {
                if (s.y>ball.y+2*scale) continue;
                cost=std::hypot((s.x-px)/rx,(s.y-py)/ry);
                if(cost>1) continue;
                // Weak residuals must still have a bright peak and lie in
                // the inner prediction ellipse. Never return a predicted
                // position without image evidence.
                if (s.mass < 27 && (s.peak < 225 || s.mass < 8 || cost > .55)) continue;
                cost-=.04*std::log(s.mass);
            }
            if (cost<best) { best=cost; selected=s; }
        }
        if (!selected.area) return 0;
        if (launch) {
            phase=Phase::Flying;
            start=time;
            // First observed sample has an unknown sub-frame release time.
            double initial=5600*scale/(origin.y-selected.y);
            vx=(selected.x-origin.x)*initial;
            vy=(selected.y-origin.y)*initial;
        } else {
            double damping=horizon/(horizon+dt);
            vx=(selected.x-ball.x)/dt*damping;
            vy=(selected.y-ball.y)/dt*damping;
        }
        ball=selected; seen=time;
        return launch?2:1;
    }
};

extern "C" GTTracker* gt_create(int w,int h) {
    if(w<128 || h<128 || w>4096 || h>8192 || w>h) return nullptr;
    try { return new GTTracker(w,h); } catch (...) { return nullptr; }
}
extern "C" void gt_destroy(GTTracker* t) { delete t; }
extern "C" int gt_origin(const GTTracker* t,float* x,float* y) {
    if(!t || !x || !y || !t->origin.area) return 0;
    *x=t->origin.x; *y=t->origin.y;
    return 1;
}
extern "C" int gt_step(GTTracker* t,const Byte* data,int stride,double time,float* x,float* y) {
    if(!t || !data || !x || !y || stride<t->width || stride>65536 ||
       !std::isfinite(time) || time<0 || time<=t->last) return 0;
    int result=0;
    try {
        if(t->phase==Phase::Pause && time-t->since>.35) {
            t->phase=Phase::Find; t->since=-1;
        }
        if(t->phase==Phase::Find) t->find(data,stride,time);
        else if(t->phase!=Phase::Pause) result=t->observe(data,stride,time);
        t->last=time;
        if(result) { *x=t->ball.x; *y=t->ball.y; }
    } catch (const std::bad_alloc&) {
        t->phase=Phase::Find; t->since=-1;
        return 0;
    }
    return result;
}

extern "C" int gt_step_lazy(GTTracker* t,Byte* data,int stride,double time,
                             float* x,float* y,GTFill fill,void* context) {
    if (!t || !fill) return 0;
    t->fill=fill;
    t->context=context;
    int status=gt_step(t,data,stride,time,x,y);
    t->fill=nullptr;
    t->context=nullptr;
    return status;
}
