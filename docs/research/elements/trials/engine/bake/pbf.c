// The rules of water/sim.glsl (double density relaxation) for the bake: many more particles, same behaviour.
#include <stdlib.h>
#include <math.h>
#include <string.h>
#define G 64
static inline int cell(int x, int y, int z) { return (((z & (G-1)) * G) + (y & (G-1))) * G + (x & (G-1)); }
void run(int n, float *p, float *v, float dt, int steps, float h, float rho0, float px, float py, float pr, float visc) {
  int *head = malloc(4 * G * G * G), *link = malloc(4 * n); float *o = malloc(12 * n), *q = malloc(12 * n), *r1 = malloc(4 * n), *r2 = malloc(4 * n);
  for (int s = 0; s < steps; s++) {
    memset(head, -1, 4 * G * G * G);
    for (int i = 0; i < n; i++) { float *x = p + 3 * i, *u = v + 3 * i;
      u[2] -= 9.81f * dt; for (int a = 0; a < 3; a++) { o[3*i+a] = x[a]; x[a] += u[a] * dt; }
      float dx = x[0] - px, dy = x[1] - py, r = sqrtf(dx*dx + dy*dy) + 1e-6f;
      if (r < pr && x[2] < 1.7f) { x[0] = px + dx / r * pr; x[1] = py + dy / r * pr; }
      if (x[2] < 0.004f) x[2] = 0.004f;
      int c = cell((int)floorf(x[0]/h), (int)floorf(x[1]/h), (int)floorf(x[2]/h)); link[i] = head[c]; head[c] = i; }
#define EACH int bx=(int)floorf(x[0]/h), by=(int)floorf(x[1]/h), bz=(int)floorf(x[2]/h); for (int a=-1;a<2;a++) for (int b=-1;b<2;b++) for (int c=-1;c<2;c++) for (int j=head[cell(bx+a,by+b,bz+c)]; j>=0; j=link[j])
    for (int i = 0; i < n; i++) { float *x = p + 3 * i, a1 = 0, a2 = 0;
      EACH { float ex=x[0]-p[3*j], ey=x[1]-p[3*j+1], ez=x[2]-p[3*j+2], d2=ex*ex+ey*ey+ez*ez; if (d2 >= h*h || i == j) continue; float w = 1 - sqrtf(d2)/h; a1 += w*w; a2 += w*w*w; }
      r1[i] = a1; r2[i] = a2; }
#define CL(x) fminf(fmaxf((x)/rho0-1,-0.35f),1.5f)
    for (int i = 0; i < n; i++) { float *x = p + 3 * i, d[3] = {0}, dv[3] = {0}, ws = 0, ri = CL(r1[i]), ni = r2[i]/(rho0*0.5f);
      EACH { float e[3]={x[0]-p[3*j],x[1]-p[3*j+1],x[2]-p[3*j+2]}, d2=e[0]*e[0]+e[1]*e[1]+e[2]*e[2]; if (d2 >= h*h || i == j) continue; float l = sqrtf(d2), w = 1 - l/h;
        float k = h/(l+1e-5f)*(0.020f*(ri+CL(r1[j]))*w + 0.024f*(ni+r2[j]/(rho0*0.5f))*w*w); for (int t=0;t<3;t++) { d[t]+=e[t]*k; dv[t]+=(v[3*j+t]-v[3*i+t])*w; } ws += w; }
      float m = sqrtf(d[0]*d[0]+d[1]*d[1]+d[2]*d[2]), lim = 0.2f*h; float f = m > lim ? lim/m : 1; for (int t=0;t<3;t++) q[3*i+t] = x[t] + d[t]*f + dv[t]/(ws+1)*visc*dt; }
    for (int i = 0; i < n; i++) { if (q[3*i+2] < 0.004f) q[3*i+2] = 0.004f; for (int t=0;t<3;t++) { v[3*i+t] = (q[3*i+t]-o[3*i+t])/dt; p[3*i+t] = q[3*i+t]; }
      if (q[3*i+2] < 0.01f) { v[3*i] *= 1-2.5f*dt; v[3*i+1] *= 1-2.5f*dt; } }
  }
  free(head); free(link); free(o); free(q); free(r1); free(r2);
}
