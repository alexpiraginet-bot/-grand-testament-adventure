// Direct D3D12 host for a user-supplied neural rendering module. It ships no
// NVIDIA file and has no network access. Colour and motion come in through
// shared memory, the processed image goes back the same way.
//   nvngx.dll --bench  <module dir> <width> <height> <preset> <frames>
//   nvngx.dll --serve  <module dir> <width> <height> <preset> <mapping name>
// The module only accepts a caller whose file is called nvngx.dll, hence the name.
#include <windows.h>
#include <d3d12.h>
#include <dxgi1_4.h>
#include <algorithm>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <deque>
#include <map>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

using u32=uint32_t;using u64=uint64_t;
static double now(){using namespace std::chrono;return duration<double,std::milli>(steady_clock::now().time_since_epoch()).count();}
[[noreturn]] static void die(const char* where,u32 code){fprintf(stderr,"ERRO %s 0x%08X\n",where,code);fflush(stderr);ExitProcess(3);}
static void ok(HRESULT hr,const char* where){if(FAILED(hr))die(where,u32(hr));}

// Same virtual layout as the module's parameter interface. MSVC stores each
// group of overloads in reverse order of declaration, so spell that out.
struct Params{
  enum Kind{None,Int,Real,Ptr};
  struct Value{Kind kind=None;long long i=0;double f=0;void* p=nullptr;};
  std::map<std::string,Value> values;
  void put(const char* n,Kind k,long long i,double f,void* p){Value v;v.kind=k;v.i=i;v.f=f;v.p=p;values[n]=v;}
  template<class T> u32 number(const char* n,T* out)const{
    auto it=values.find(n);if(it==values.end()||it->second.kind==Ptr||!out)return 0xBAD00010;
    *out=it->second.kind==Int?T(it->second.i):T(it->second.f);return 1;}
  u32 pointer(const char* n,void** out)const{
    auto it=values.find(n);if(it==values.end()||it->second.kind!=Ptr||!out)return 0xBAD00010;
    *out=it->second.p;return 1;}
  virtual void setP(const char* n,void* v){put(n,Ptr,0,0,v);}
  virtual void set12(const char* n,void* v){put(n,Ptr,0,0,v);}
  virtual void set11(const char* n,void* v){put(n,Ptr,0,0,v);}
  virtual void setI(const char* n,int v){put(n,Int,v,0,nullptr);}
  virtual void setU(const char* n,unsigned v){put(n,Int,v,0,nullptr);}
  virtual void setD(const char* n,double v){put(n,Real,0,v,nullptr);}
  virtual void setF(const char* n,float v){put(n,Real,0,v,nullptr);}
  virtual void setL(const char* n,unsigned long long v){put(n,Int,(long long)v,0,nullptr);}
  virtual u32 getP(const char* n,void** v)const{return pointer(n,v);}
  virtual u32 get12(const char* n,void** v)const{return pointer(n,v);}
  virtual u32 get11(const char* n,void** v)const{return pointer(n,v);}
  virtual u32 getI(const char* n,int* v)const{return number(n,v);}
  virtual u32 getU(const char* n,unsigned* v)const{return number(n,v);}
  virtual u32 getD(const char* n,double* v)const{return number(n,v);}
  virtual u32 getF(const char* n,float* v)const{return number(n,v);}
  virtual u32 getL(const char* n,unsigned long long* v)const{return number(n,v);}
  virtual void Reset(){values.clear();}
};
static u32 ratio(Params* p){if(p)p->setF("DLSSNR.ScalingRatio",1);return 1;}

using Init=u32(*)(unsigned long long,const wchar_t*,ID3D12Device*,u32,const Params*);
using Create=u32(*)(ID3D12GraphicsCommandList*,u32,Params*,void**);
using Evaluate=u32(*)(ID3D12GraphicsCommandList*,const void*,const Params*,void*);
using Release=u32(*)(void*);
using Shutdown=u32(*)(ID3D12Device*);

constexpr u32 LANES=4;
struct Lane{
  ID3D12CommandAllocator* pool=nullptr;ID3D12GraphicsCommandList* list=nullptr;
  ID3D12Resource *up=nullptr,*down=nullptr;uint8_t *in=nullptr,*out=nullptr;
  u64 fence=0;
};
struct Host{
  u32 w,h,pitch;ID3D12Device* device=nullptr;ID3D12CommandQueue* queue=nullptr;ID3D12Fence* fence=nullptr;HANDLE event=nullptr;u64 value=0;
  ID3D12Resource *color=nullptr,*motion=nullptr,*depth=nullptr,*output=nullptr;Lane lanes[LANES];
  ID3D12QueryHeap* clock=nullptr;ID3D12Resource* ticks=nullptr;u64* tick=nullptr;u64 hz=1;
  Params params;void* handle=nullptr;Evaluate evaluate=nullptr;Release release=nullptr;Shutdown shutdown=nullptr;

  ID3D12Resource* buffer(u64 size,D3D12_HEAP_TYPE type){
    D3D12_HEAP_PROPERTIES hp{};hp.Type=type;D3D12_RESOURCE_DESC d{};d.Dimension=D3D12_RESOURCE_DIMENSION_BUFFER;d.Width=size;d.Height=1;
    d.DepthOrArraySize=1;d.MipLevels=1;d.SampleDesc.Count=1;d.Layout=D3D12_TEXTURE_LAYOUT_ROW_MAJOR;ID3D12Resource* r=nullptr;
    ok(device->CreateCommittedResource(&hp,D3D12_HEAP_FLAG_NONE,&d,type==D3D12_HEAP_TYPE_UPLOAD?D3D12_RESOURCE_STATE_GENERIC_READ:D3D12_RESOURCE_STATE_COPY_DEST,nullptr,IID_PPV_ARGS(&r)),"buffer");return r;}
  ID3D12Resource* texture(DXGI_FORMAT f){
    D3D12_HEAP_PROPERTIES hp{};hp.Type=D3D12_HEAP_TYPE_DEFAULT;D3D12_RESOURCE_DESC d{};d.Dimension=D3D12_RESOURCE_DIMENSION_TEXTURE2D;d.Width=w;d.Height=h;
    d.DepthOrArraySize=1;d.MipLevels=1;d.Format=f;d.SampleDesc.Count=1;d.Flags=D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS;ID3D12Resource* r=nullptr;
    ok(device->CreateCommittedResource(&hp,D3D12_HEAP_FLAG_NONE,&d,D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE,nullptr,IID_PPV_ARGS(&r)),"texture");return r;}
  static void move(ID3D12GraphicsCommandList* l,ID3D12Resource* r,D3D12_RESOURCE_STATES a,D3D12_RESOURCE_STATES b){
    D3D12_RESOURCE_BARRIER x{};x.Type=D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;x.Transition.pResource=r;x.Transition.StateBefore=a;x.Transition.StateAfter=b;
    x.Transition.Subresource=D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES;l->ResourceBarrier(1,&x);}
  D3D12_TEXTURE_COPY_LOCATION tex(ID3D12Resource* r){D3D12_TEXTURE_COPY_LOCATION x{};x.pResource=r;x.Type=D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX;return x;}
  D3D12_TEXTURE_COPY_LOCATION buf(ID3D12Resource* r,u64 offset,DXGI_FORMAT f){D3D12_TEXTURE_COPY_LOCATION x{};x.pResource=r;x.Type=D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT;
    x.PlacedFootprint.Offset=offset;x.PlacedFootprint.Footprint={f,w,h,1,pitch};return x;}
  void wait(u64 v,HANDLE own=nullptr){HANDLE e=own?own:event;if(fence->GetCompletedValue()<v){ok(fence->SetEventOnCompletion(v,e),"espera");if(WaitForSingleObject(e,20000)!=WAIT_OBJECT_0)die("tempo da GPU",u32(device->GetDeviceRemovedReason()));}}
  ID3D12GraphicsCommandList* begin(Lane& l){wait(l.fence);ok(l.pool->Reset(),"pool");ok(l.list->Reset(l.pool,nullptr),"lista");return l.list;}
  void end(Lane& l){ok(l.list->Close(),"fechar");ID3D12CommandList* c=l.list;queue->ExecuteCommandLists(1,&c);ok(queue->Signal(fence,++value),"sinal");l.fence=value;}
  u64 plane()const{return u64(pitch)*h;}

  Host(const std::wstring& dir,u32 W,u32 H,int preset):w(W),h(H),pitch((W*4+255)&~255u){
    IDXGIFactory4* factory=nullptr;ok(CreateDXGIFactory1(IID_PPV_ARGS(&factory)),"DXGI");IDXGIAdapter1* a=nullptr,*pick=nullptr;
    for(u32 i=0;factory->EnumAdapters1(i,&a)==S_OK;i++){DXGI_ADAPTER_DESC1 d{};a->GetDesc1(&d);if(!pick&&d.VendorId==0x10DE)pick=a;else a->Release();}
    if(!pick)die("placa NVIDIA",0);
    ok(D3D12CreateDevice(pick,D3D_FEATURE_LEVEL_12_0,IID_PPV_ARGS(&device)),"D3D12");
    D3D12_COMMAND_QUEUE_DESC q{};ok(device->CreateCommandQueue(&q,IID_PPV_ARGS(&queue)),"fila");queue->GetTimestampFrequency(&hz);
    ok(device->CreateFence(0,D3D12_FENCE_FLAG_NONE,IID_PPV_ARGS(&fence)),"fence");event=CreateEventW(nullptr,FALSE,FALSE,nullptr);
    D3D12_RANGE none{};
    for(auto& l:lanes){ok(device->CreateCommandAllocator(D3D12_COMMAND_LIST_TYPE_DIRECT,IID_PPV_ARGS(&l.pool)),"pool");
      ok(device->CreateCommandList(0,D3D12_COMMAND_LIST_TYPE_DIRECT,l.pool,nullptr,IID_PPV_ARGS(&l.list)),"lista");ok(l.list->Close(),"lista");
      l.up=buffer(plane()*2,D3D12_HEAP_TYPE_UPLOAD);l.down=buffer(plane(),D3D12_HEAP_TYPE_READBACK);
      ok(l.up->Map(0,&none,(void**)&l.in),"map");ok(l.down->Map(0,nullptr,(void**)&l.out),"map");}
    color=texture(DXGI_FORMAT_R8G8B8A8_UNORM);output=texture(DXGI_FORMAT_R8G8B8A8_UNORM);motion=texture(DXGI_FORMAT_R16G16_FLOAT);depth=texture(DXGI_FORMAT_R32_FLOAT);
    D3D12_QUERY_HEAP_DESC qd{};qd.Type=D3D12_QUERY_HEAP_TYPE_TIMESTAMP;qd.Count=2*LANES;ok(device->CreateQueryHeap(&qd,IID_PPV_ARGS(&clock)),"tempo");
    ticks=buffer(16*LANES,D3D12_HEAP_TYPE_READBACK);ok(ticks->Map(0,nullptr,(void**)&tick),"tempo");

    std::wstring file=dir+L"\\nvngx_dlssnr.dll";
    HMODULE m=LoadLibraryExW(file.c_str(),nullptr,LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR|LOAD_LIBRARY_SEARCH_SYSTEM32);if(!m)die("modulo",GetLastError());
    auto init=(Init)GetProcAddress(m,"NVSDK_NGX_D3D12_Init_Ext");auto create=(Create)GetProcAddress(m,"NVSDK_NGX_D3D12_CreateFeature");
    evaluate=(Evaluate)GetProcAddress(m,"NVSDK_NGX_D3D12_EvaluateFeature");release=(Release)GetProcAddress(m,"NVSDK_NGX_D3D12_ReleaseFeature");
    shutdown=(Shutdown)GetProcAddress(m,"NVSDK_NGX_D3D12_Shutdown1");if(!init||!create||!evaluate||!release||!shutdown)die("funcoes do modulo",0);
    u32 r=init(0x0876232Cull,dir.c_str(),device,0x15,nullptr);if(r!=1)die("iniciar modulo",r);
    Params& p=params;
    for(auto k:{"DLSSNR.Width","DLSSNR.InputWidth","DLSSNR.OutputWidth","DLSSNR.Output.Width","Width"})p.setU(k,w);
    for(auto k:{"DLSSNR.Height","DLSSNR.InputHeight","DLSSNR.OutputHeight","DLSSNR.Output.Height","Height"})p.setU(k,h);
    p.setU("DLSSNR.Upscaling",0);p.setF("DLSSNR.Scale",1);p.setF("DLSSNR.ScalingRatio",1);p.setP("DLSSNRComputeScalingRatioCallback",(void*)&ratio);
    p.setI("DLSSNR.Hint.Render.Preset",preset);p.setI("PerfQualityValue",1);p.setU("CreationNodeMask",1);p.setU("VisibilityNodeMask",1);
    auto* l=begin(lanes[0]);r=create(l,18,&params,&handle);if(r!=1||!handle)die("criar NR",r);end(lanes[0]);wait(lanes[0].fence);
    p.set12("DLSSNR.Color",color);p.set12("DLSSNR.Output",output);p.set12("DLSSNR.MVec",motion);p.set12("DLSSNR.Depth",depth);
    for(auto k:{"Color","Output","MVec","Depth"}){std::string b=std::string("DLSSNR.")+k+"Subrect";
      p.setU((b+"BaseX").c_str(),0);p.setU((b+"BaseY").c_str(),0);p.setU((b+"Width").c_str(),w);p.setU((b+"Height").c_str(),h);}
    p.setF("DLSSNR.MVecScaleX",1);p.setF("DLSSNR.MVecScaleY",1);p.setI("DLSSNR.DepthInverted",1);p.setI("DLSS.Indicator.Invert.X.Axis",0);p.setI("DLSS.Indicator.Invert.Y.Axis",0);
    p.setI("DLSSNR.Enabled",1);p.setI("DLSSNR.Style",0);p.setF("DLSSNR.Intensity",1);p.setF("DLSSNR.LocalToneStrength",1);p.setF("DLSSNR.LocalStructureStrength",1);
    p.setF("DLSSNR.SkinStructureStrength",-1);p.setI("DLSSNR.UseAutoMask",0);p.setI("DLSSNR.UICorrection",0);
  }
  void rows(uint8_t* to,u32 tp,const uint8_t* from,u32 fp){if(tp==fp)memcpy(to,from,size_t(tp)*h);else for(u32 y=0;y<h;y++)memcpy(to+size_t(y)*tp,from+size_t(y)*fp,w*4);}
  /** Queue one frame. The result is ready once lanes[n].fence completes. */
  void submit(u32 n,const uint8_t* rgba,const uint8_t* vectors,bool reset){
    Lane& l=lanes[n];auto* c=begin(l);rows(l.in,pitch,rgba,w*4);rows(l.in+plane(),pitch,vectors,w*4);
    const auto SRV=D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE,DST=D3D12_RESOURCE_STATE_COPY_DEST,SRC=D3D12_RESOURCE_STATE_COPY_SOURCE,UAV=D3D12_RESOURCE_STATE_UNORDERED_ACCESS;
    move(c,color,SRV,DST);move(c,motion,SRV,DST);
    auto a=tex(color),b=buf(l.up,0,DXGI_FORMAT_R8G8B8A8_UNORM);c->CopyTextureRegion(&a,0,0,0,&b,nullptr);
    a=tex(motion);b=buf(l.up,plane(),DXGI_FORMAT_R16G16_FLOAT);c->CopyTextureRegion(&a,0,0,0,&b,nullptr);
    move(c,color,DST,SRV);move(c,motion,DST,SRV);move(c,output,SRV,UAV);
    params.setI("DLSSNR.Reset",reset?1:0);
    c->EndQuery(clock,D3D12_QUERY_TYPE_TIMESTAMP,2*n);
    u32 r=evaluate(c,handle,&params,nullptr);if(r!=1)die("avaliar NR",r);
    c->EndQuery(clock,D3D12_QUERY_TYPE_TIMESTAMP,2*n+1);c->ResolveQueryData(clock,D3D12_QUERY_TYPE_TIMESTAMP,2*n,2,ticks,16*n);
    move(c,output,UAV,SRC);a=buf(l.down,0,DXGI_FORMAT_R8G8B8A8_UNORM);b=tex(output);c->CopyTextureRegion(&a,0,0,0,&b,nullptr);
    move(c,output,SRC,SRV);end(l);
  }
  double gpuMs(u32 n){return double(tick[2*n+1]-tick[2*n])*1000/double(hz);}
  ~Host(){wait(value);release(handle);shutdown(device);}
};
static std::wstring wide(const char* s){int n=MultiByteToWideChar(CP_UTF8,0,s,-1,nullptr,0);std::wstring r(n-1,0);MultiByteToWideChar(CP_UTF8,0,s,-1,r.data(),n);return r;}

int main(int argc,char** argv){
  if(argc<7){fprintf(stderr,"argumentos\n");return 2;}
  const std::string mode=argv[1];const u32 w=atoi(argv[3]),h=atoi(argv[4]);const int preset=atoi(argv[5]);
  if(w<64||h<64||w>3840||h>2160)die("resolucao",0);
  wchar_t folder[1024];const DWORD length=GetFullPathNameW(wide(argv[2]).c_str(),1024,folder,nullptr);if(!length||length>=1024)die("pasta",GetLastError());
  double t0=now();Host host(folder,w,h,preset);const size_t size=size_t(w)*h*4;
  if(mode=="--bench"){
    printf("pronto em %.0f ms\n",now()-t0);const u32 n=atoi(argv[6]);
    std::vector<uint8_t> image(size),zero(size),back(size);
    if(argc>7){FILE* f=fopen(argv[7],"rb");if(!f||fread(image.data(),1,size,f)!=size)die("imagem",0);fclose(f);}
    std::vector<double> gpu,wall;
    for(u32 depth:{1u,2u}){gpu.clear();double a=0;const u32 skip=20;
      for(u32 i=0;i<n;i++){if(i==skip)a=now();const u32 k=i%LANES;
        if(i>=depth){const u32 d=(i-depth)%LANES;host.wait(host.lanes[d].fence);host.rows(back.data(),w*4,host.lanes[d].out,host.pitch);if(i-depth>=skip)gpu.push_back(host.gpuMs(d));}
        host.submit(k,image.data(),zero.data(),i==0);}
      double total=(now()-a)/(n-skip);std::sort(gpu.begin(),gpu.end());
      printf("%ux%u preset %d fila %u: rede %.2f ms (p95 %.2f), quadro completo %.2f ms = %.0f FPS\n",w,h,preset,depth,gpu[gpu.size()/2],gpu[gpu.size()*95/100],total,1000/total);}
    if(argc>8){host.wait(host.value);FILE* f=fopen(argv[8],"wb");fwrite(back.data(),1,size,f);fclose(f);}
    return 0;
  }
  // Two slots, each with colour, motion and its own answer. Command byte:
  // 2 = continue or 3 = reset, +4 for the second slot; 255 ends. Two images may
  // be on their way at once. A slot is free again after its answer was read.
  if(mode=="--serve"){
    HANDLE in=GetStdHandle(STD_INPUT_HANDLE),out=GetStdHandle(STD_OUTPUT_HANDLE);
    HANDLE map=OpenFileMappingA(FILE_MAP_ALL_ACCESS,FALSE,argv[6]);if(!map)die("memoria",GetLastError());
    auto* view=(uint8_t*)MapViewOfFile(map,FILE_MAP_ALL_ACCESS,0,0,size*6);if(!view)die("memoria",GetLastError());
    auto send=[&](const void* data,DWORD n){DWORD done=0;if(!WriteFile(out,data,n,&done,nullptr)||done!=n)ExitProcess(0);};
    const u32 hello[3]={0x354b4f4c,w,h};send(hello,sizeof hello);
    fprintf(stderr,"NR direto %ux%u preset %d pronto em %.0f ms\n",w,h,preset,now()-t0);fflush(stderr);
    struct Job{u32 lane,slot;double start;};
    std::deque<Job> jobs;std::mutex lock;std::condition_variable ready;bool ended=false;
    // Answers leave in order from their own thread, so this one can accept and
    // start the next image while the previous is still being computed.
    std::thread answers([&]{
      double sum=0;HANDLE signal=CreateEventW(nullptr,FALSE,FALSE,nullptr);
      for(u32 i=0;;i++){
        Job job;{std::unique_lock<std::mutex> hold(lock);ready.wait(hold,[&]{return ended||!jobs.empty();});if(jobs.empty())return;job=jobs.front();jobs.pop_front();}
        host.wait(host.lanes[job.lane].fence,signal);
        host.rows(view+size*(4+job.slot),w*4,host.lanes[job.lane].out,host.pitch);
        sum+=host.gpuMs(job.lane);
        const u32 reply[4]={0x4e525831,i,1,u32((now()-job.start)*1000)};send(reply,sizeof reply);
        if(i&&i%240==0){fprintf(stderr,"NR quadro %u rede %.2f ms\n",i,sum/240);fflush(stderr);sum=0;}
      }
    });
    for(u32 i=0;;i++){
      uint8_t command=0;DWORD n=0;if(!ReadFile(in,&command,1,&n,nullptr)||n!=1||command==255)break;
      if((command&~4)!=2&&(command&~4)!=3)die("comando",command);
      const double start=now();const u32 second=(command>>2)&1,lane=i%LANES;const uint8_t* slot=view+(second?size*2:0);
      host.submit(lane,slot,slot+size,(command&1)||i==0);
      {std::lock_guard<std::mutex> hold(lock);jobs.push_back({lane,second,start});}ready.notify_one();
    }
    {std::lock_guard<std::mutex> hold(lock);ended=true;}ready.notify_one();answers.join();
    return 0;
  }
  die("modo",0);
}
