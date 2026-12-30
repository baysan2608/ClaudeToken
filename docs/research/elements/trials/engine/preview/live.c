#include <stdlib.h>
#include <math.h>
#include <string.h>
#define G 32
typedef struct {float x,y,z,w;} V4;
static int cell(int x,int y,int z){return (((z&(G-1))*G)+(y&(G-1)))*G+(x&(G-1));}
static V4 at(const V4*s,float u){float f=fminf(fmaxf(u,0),1)*15;int i=(int)f;if(i>14)i=14;f-=i;V4 a=s[i],b=s[i+1];V4 r={a.x+(b.x-a.x)*f,a.y+(b.y-a.y)*f,a.z+(b.z-a.z)*f,a.w+(b.w-a.w)*f};return r;}
float r1[65536];
void step(int n,V4*p,V4*v,const V4*sp,const V4*sv,float hold,float dt,float h,float rho0,float br,float ks,float kn,float visc,float pull,float drag,float swirl,float wide,float wild){
 static int head[G*G*G];static int link[65536];static V4 o[65536],q[65536];static float r2[65536];
 memset(head,-1,sizeof head);
 for(int i=0;i<n;i++){V4 s=at(sp,p[i].w),u=at(sv,p[i].w),a=at(sp,fminf(p[i].w+.04f,1)),b=at(sp,fmaxf(p[i].w-.04f,0));
  float t[3]={a.x-b.x,a.y-b.y,a.z-b.z},tl=sqrtf(t[0]*t[0]+t[1]*t[1]+t[2]*t[2])+1e-6f;for(int k=0;k<3;k++)t[k]/=tl;
  // a band, not a rope: every particle has its place across it too
  float U=p[i].w,la=fmodf(i*.754877f,1)*2-1,wd=wide*4*U*(1-U)*(.35f+1.3f*U)*fminf(u.w,1),dt3=t[1];float b3[3]={-t[0]*dt3+.25f*t[2],1-t[1]*dt3,-t[2]*dt3-.25f*t[0]},bl=sqrtf(b3[0]*b3[0]+b3[1]*b3[1]+b3[2]*b3[2])+1e-5f;
  float bow=(1-la*la)*wd*.45f;float n3[3]={(t[1]*b3[2]-t[2]*b3[1])/bl,(t[2]*b3[0]-t[0]*b3[2])/bl,(t[0]*b3[1]-t[1]*b3[0])/bl};
  s.x+=b3[0]/bl*la*wd+n3[0]*bow;s.y+=b3[1]/bl*la*wd+n3[1]*bow;s.z+=b3[2]/bl*la*wd+n3[2]*bow;
  float d[3]={s.x-p[i].x,s.y-p[i].y,s.z-p[i].z},l=sqrtf(d[0]*d[0]+d[1]*d[1]+d[2]*d[2])+1e-6f;for(int k=0;k<3;k++)d[k]/=l;
  float loose=fmodf(i*.569840f,1);float k=hold*u.w*(loose<wild?.10f+.5f*loose/wild:1),e=fmaxf(l-s.w*.55f,0)*pull;float c[3]={-(t[1]*d[2]-t[2]*d[1]),-(t[2]*d[0]-t[0]*d[2]),-(t[0]*d[1]-t[1]*d[0])};
  float *vv=(float*)&v[i],*uu=(float*)&u;for(int j=0;j<3;j++)vv[j]+=dt*((j==1?-9.81f*(1-.94f*k):0)+k*d[j]*e+k*(uu[j]+c[j]*swirl-vv[j])*drag);
  float m=sqrtf(vv[0]*vv[0]+vv[1]*vv[1]+vv[2]*vv[2]);if(m>16)for(int j=0;j<3;j++)vv[j]*=16/m;
  o[i]=p[i];p[i].x+=vv[0]*dt;p[i].y+=vv[1]*dt;p[i].z+=vv[2]*dt;float r=hypotf(p[i].x,p[i].z);if(p[i].y<1.85f&&r<br){p[i].x*=br/r;p[i].z*=br/r;}
  if(p[i].y<.006f)p[i].y=.006f;int cc=cell(floorf(p[i].x/h),floorf(p[i].y/h),floorf(p[i].z/h));link[i]=head[cc];head[cc]=i;}
#define EACH int bx=floorf(p[i].x/h),by=floorf(p[i].y/h),bz=floorf(p[i].z/h);for(int A=-1;A<2;A++)for(int B=-1;B<2;B++)for(int C=-1;C<2;C++)for(int j=head[cell(bx+A,by+B,bz+C)];j>=0;j=link[j])
 for(int i=0;i<n;i++){float a=0,b=0;EACH{if(j==i)continue;float x=p[i].x-p[j].x,y=p[i].y-p[j].y,z=p[i].z-p[j].z,l=x*x+y*y+z*z;if(l>=h*h)continue;l=1-sqrtf(l)/h;a+=l*l;b+=l*l*l;}r1[i]=a;r2[i]=b;}
#define CL(x) fminf(fmaxf((x)/rho0-1,-.35f),1.5f)
 for(int i=0;i<n;i++){float d[3]={0},w[3]={0},ws=0,ri=CL(r1[i]),ni=r2[i]/(rho0*.5f);EACH{if(j==i)continue;float e[3]={p[i].x-p[j].x,p[i].y-p[j].y,p[i].z-p[j].z},l=e[0]*e[0]+e[1]*e[1]+e[2]*e[2];if(l>=h*h)continue;l=sqrtf(l);float f=1-l/h,k=h/(l+1e-5f)*(ks*(ri+CL(r1[j]))*f+kn*(ni+r2[j]/(rho0*.5f))*f*f);
   for(int t=0;t<3;t++){d[t]+=e[t]*k;w[t]+=(((float*)&v[j])[t]-((float*)&v[i])[t])*f;}ws+=f;}
  float m=sqrtf(d[0]*d[0]+d[1]*d[1]+d[2]*d[2]),L=.2f*h,f=m>L?L/m:1;q[i].x=p[i].x+d[0]*f+w[0]/(ws+1)*visc*dt;q[i].y=p[i].y+d[1]*f+w[1]/(ws+1)*visc*dt;q[i].z=p[i].z+d[2]*f+w[2]/(ws+1)*visc*dt;}
 for(int i=0;i<n;i++){if(q[i].y<.006f)q[i].y=.006f;v[i].x=(q[i].x-o[i].x)/dt;v[i].y=(q[i].y-o[i].y)/dt;v[i].z=(q[i].z-o[i].z)/dt;if(q[i].y<.012f){v[i].x*=1-2.5f*dt;v[i].z*=1-2.5f*dt;}
  float m=sqrtf(v[i].x*v[i].x+v[i].y*v[i].y+v[i].z*v[i].z);v[i].w=v[i].w*.7f+m*.3f;p[i].x=q[i].x;p[i].y=q[i].y;p[i].z=q[i].z;}
}
