/**
 * 网络拦截的 native 实现，两条链路：
 * 1. 系统 HTTP 拦截器：dlopen 加载 libhttp_interceptor.so 并动态取符号，
 *    注册 response 阶段只读拦截器与 request 阶段拦截器，只在观测点旁路取数据，
 *    永远返回 OH_CONTINUE，不修改任何请求与响应。
 * 2. createHttp 包装：用 napi 把 @ohos.net.http 的 createHttp 换成包装函数，
 *    原样返回宿主的请求对象，只额外记录 URL / method / 请求头。
 * 采集结果通过 threadsafe function 抛回 JS 线程，native 侧不持有 JS 对象。
 */
#include <napi/native_api.h>
#include <dlfcn.h>
#include <cstdlib>
#include <cstring>
#include <chrono>
#include <mutex>
#include <new>
#include <string>

#include "network/netstack/http_interceptor.h"
#include "network/netstack/http_interceptor_type.h"

namespace {

// 与 JS 侧约定的返回码
constexpr int32_t PRISM_RESULT_OK = 0;
constexpr int32_t PRISM_ERR_NOT_SUPPORTED = -2;
constexpr int32_t PRISM_ERR_STATE = -3;

// 默认拦截器组 id，取 "PRIS" 的十六进制
constexpr int32_t PRISM_DEFAULT_GROUP_ID = 0x50524953;

// 各字段的拷贝上限。超出一律截断，防止大包把工具内存撑爆
constexpr size_t MAX_URL_COPY = 4096;
constexpr size_t MAX_HEADER_COPY = 8192;
constexpr size_t MAX_BODY_COPY = 256 * 1024;
constexpr size_t MAX_METHOD_COPY = 64;

using AddReadOnlyFn = int32_t (*)(OH_Http_Interceptor *);
using AddWritableFn = int32_t (*)(OH_Http_Interceptor *);
using RemoveFn = int32_t (*)(OH_Http_Interceptor *);
using RemoveAllFn = int32_t (*)(int32_t);
using ControlFn = int32_t (*)(int32_t);

// 动态加载到的系统符号。任一为空即表示当前系统不支持拦截器能力
struct PrismApi {
  AddReadOnlyFn addReadOnly = nullptr;
  AddWritableFn addWritable = nullptr;
  RemoveFn removeInterceptor = nullptr;
  RemoveAllFn removeAll = nullptr;
  ControlFn startAll = nullptr;
  ControlFn stopAll = nullptr;
};

// threadsafe function 上传递的数据种类
enum PrismTsfnKind {
  PRISM_TSFN_GLOBAL_RESPONSE = 1,
  PRISM_TSFN_PATCHED_REQUEST = 2,
  PRISM_TSFN_REQUEST_EVENT = 3
};

// 一次抓取的内容。全是值类型，跨线程传递时整块 new 出来、用完 delete
struct Capture {
  PrismTsfnKind kind = PRISM_TSFN_GLOBAL_RESPONSE;
  std::string url;
  std::string method;
  std::string reqHeaders;
  std::string reqBody;
  int32_t reqBodyLength = 0;
  bool reqTruncated = false;
  std::string respHeaders;
  std::string respBody;
  int32_t respBodyLength = 0;
  bool respTruncated = false;
  int32_t statusCode = 0;
  double dnsTiming = 0;
  double tcpTiming = 0;
  double tlsTiming = 0;
  double firstSendTiming = 0;
  double firstReceiveTiming = 0;
  double totalFinishTiming = 0;
  double redirectTiming = 0;
  int64_t capturedAtMs = 0;
};

// dlopen 句柄，非空表示符号已加载
void *g_lib = nullptr;
PrismApi g_api;
OH_Http_Interceptor g_interceptor = {0, OH_STAGE_RESPONSE, OH_TYPE_READ_ONLY, nullptr, 0};
OH_Http_Interceptor g_interceptorRequest =
    {0, OH_STAGE_REQUEST, OH_TYPE_MODIFY_NETWORK_KIT, nullptr, 0};
bool g_installed = false;
bool g_installedRequest = false;
int32_t g_groupId = PRISM_DEFAULT_GROUP_ID;

// 保护 g_tsfn 的锁：注册回调与网络线程取用可能并发
std::mutex g_tsfnMutex;
napi_threadsafe_function g_tsfn = nullptr;

// 判断回调是否可用。加锁读，避免与注册 / 摘除竞争
bool tsfnReady() {
  std::lock_guard<std::mutex> lock(g_tsfnMutex);
  return g_tsfn != nullptr;
}

bool g_patched = false;
napi_ref g_origCreateHttpRef = nullptr;
napi_ref g_patchedHttpModuleRef = nullptr;

struct PatchedRequest {
  PrismTsfnKind kind = PRISM_TSFN_PATCHED_REQUEST;
  std::string url;
  std::string method;
  std::string reqHeaders;
  int64_t startedAtMs = 0;
  napi_ref promiseRef = nullptr;
};

/**
 * 惰性加载 libhttp_interceptor.so。用 dlopen + dlsym 而不是直接链接，
 * 这样在低版本系统上模块照样能加载，只是能力探测返回 false。
 */
bool ensureApi() {
  if (g_api.addReadOnly != nullptr) {
    return true;
  }
  g_lib = dlopen("libhttp_interceptor.so", RTLD_NOW | RTLD_LOCAL);
  if (g_lib == nullptr) {
    return false;
  }
  g_api.addReadOnly =
      reinterpret_cast<AddReadOnlyFn>(dlsym(g_lib, "OH_Http_AddReadOnlyInterceptor"));
  g_api.addWritable =
      reinterpret_cast<AddWritableFn>(dlsym(g_lib, "OH_Http_AddWritableInterceptor"));
  g_api.removeInterceptor =
      reinterpret_cast<RemoveFn>(dlsym(g_lib, "OH_Http_RemoveInterceptor"));
  g_api.removeAll =
      reinterpret_cast<RemoveAllFn>(dlsym(g_lib, "OH_Http_RemoveAllInterceptors"));
  g_api.startAll =
      reinterpret_cast<ControlFn>(dlsym(g_lib, "OH_Http_StartAllInterceptors"));
  g_api.stopAll =
      reinterpret_cast<ControlFn>(dlsym(g_lib, "OH_Http_StopAllInterceptors"));
  return g_api.addReadOnly != nullptr && g_api.removeAll != nullptr &&
         g_api.startAll != nullptr && g_api.stopAll != nullptr;
}

/**
 * 有上限的拷贝，同时回填真实长度与是否截断，
 * 让 JS 侧能区分「内容就这么多」和「只给了一部分」。
 */
void copyLimited(const char *buf, uint32_t length, size_t cap,
                 std::string *out, int32_t *fullLength, bool *truncated) {
  if (fullLength != nullptr) {
    *fullLength = (buf == nullptr) ? 0 : static_cast<int32_t>(length);
  }
  if (buf == nullptr || length == 0 || out == nullptr) {
    return;
  }
  size_t take = length;
  bool cut = false;
  if (take > cap) {
    take = cap;
    cut = true;
  }
  out->assign(buf, take);
  if (truncated != nullptr && cut) {
    *truncated = true;
  }
}

// 把头链表拼成「一行一个头」的文本，超过上限即停
void appendHeaders(OH_Http_Interceptor_Headers *head, size_t cap, std::string *out) {
  if (head == nullptr || out == nullptr) {
    return;
  }
  OH_Http_Interceptor_Headers *cur = head;
  while (cur != nullptr && out->size() < cap) {
    if (cur->data != nullptr) {
      size_t remain = cap - out->size();
      size_t len = strnlen(cur->data, remain);
      out->append(cur->data, len);
      if (len < remain && out->size() < cap) {
        out->push_back('\n');
      }
    }
    cur = cur->next;
  }
}

// 把 JS 的头对象拼成同样的文本格式，保证两种来源在面板上长得一样
void appendJsHeaders(napi_env env, napi_value headerObj, size_t cap, std::string *out) {
  if (headerObj == nullptr || out == nullptr) {
    return;
  }
  napi_valuetype t = napi_undefined;
  if (napi_typeof(env, headerObj, &t) != napi_ok || t != napi_object) {
    return;
  }
  napi_value names = nullptr;
  if (napi_get_all_property_names(env, headerObj, napi_key_own_only,
                                  napi_key_skip_symbols, napi_key_numbers_to_strings,
                                  &names) != napi_ok || names == nullptr) {
    return;
  }
  uint32_t count = 0;
  if (napi_get_array_length(env, names, &count) != napi_ok) {
    return;
  }
  for (uint32_t i = 0; i < count && out->size() < cap; i++) {
    napi_value key = nullptr;
    if (napi_get_element(env, names, i, &key) != napi_ok || key == nullptr) {
      continue;
    }
    char kbuf[256] = {0};
    size_t klen = 0;
    if (napi_get_value_string_utf8(env, key, kbuf, sizeof(kbuf), &klen) != napi_ok) {
      continue;
    }
    napi_value val = nullptr;
    if (napi_get_property(env, headerObj, key, &val) != napi_ok || val == nullptr) {
      continue;
    }
    napi_value strVal = nullptr;
    if (napi_coerce_to_string(env, val, &strVal) != napi_ok || strVal == nullptr) {
      continue;
    }
    char vbuf[1024] = {0};
    size_t vlen = 0;
    if (napi_get_value_string_utf8(env, strVal, vbuf, sizeof(vbuf), &vlen) != napi_ok) {
      continue;
    }
    if (out->size() + klen + vlen + 4 >= cap) {
      out->append("...(已截断)");
      break;
    }
    out->append(kbuf, klen);
    out->push_back(':');
    out->push_back(' ');
    out->append(vbuf, vlen);
    out->push_back('\n');
  }
}

// 一组 set*Prop 小工具，统一吞掉 napi 设置属性失败的情况
void setStringProp(napi_env env, napi_value obj, const char *name, const std::string &value) {
  napi_value str = nullptr;
  if (napi_create_string_utf8(env, value.c_str(), value.size(), &str) == napi_ok) {
    napi_set_named_property(env, obj, name, str);
  }
}

void setIntProp(napi_env env, napi_value obj, const char *name, int32_t value) {
  napi_value num = nullptr;
  if (napi_create_int32(env, value, &num) == napi_ok) {
    napi_set_named_property(env, obj, name, num);
  }
}

void setDoubleProp(napi_env env, napi_value obj, const char *name, double value) {
  napi_value num = nullptr;
  if (napi_create_double(env, value, &num) == napi_ok) {
    napi_set_named_property(env, obj, name, num);
  }
}

void setBoolProp(napi_env env, napi_value obj, const char *name, bool value) {
  napi_value flag = nullptr;
  if (napi_get_boolean(env, value, &flag) == napi_ok) {
    napi_set_named_property(env, obj, name, flag);
  }
}

/**
 * JS 线程上的回调：把 native 数据转成 JS 对象交给回调函数。
 * 无论成功与否都必须释放传入的 data，否则每抓一条就漏一块内存。
 */
void onCaptured(napi_env env, napi_value jsCallback, void * , void *data) {
  if (data == nullptr) {
    return;
  }
  PrismTsfnKind kind = static_cast<Capture *>(data)->kind;
  if (kind == PRISM_TSFN_PATCHED_REQUEST) {
    PatchedRequest *req = static_cast<PatchedRequest *>(data);
    if (jsCallback != nullptr && req->promiseRef != nullptr) {
      napi_value promise = nullptr;
      if (napi_get_reference_value(env, req->promiseRef, &promise) == napi_ok &&
          promise != nullptr) {
        napi_value obj = nullptr;
        if (napi_create_object(env, &obj) == napi_ok) {
          setStringProp(env, obj, "kind", "patched");
          setStringProp(env, obj, "url", req->url);
          setStringProp(env, obj, "method", req->method);
          setStringProp(env, obj, "reqHeaders", req->reqHeaders);
          napi_value num = nullptr;
          if (napi_create_int64(env, req->startedAtMs, &num) == napi_ok) {
            napi_set_named_property(env, obj, "startedAtMs", num);
          }
          napi_set_named_property(env, obj, "promise", promise);
          napi_value undefined = nullptr;
          napi_get_undefined(env, &undefined);
          napi_value argv[1] = {obj};
          napi_call_function(env, undefined, jsCallback, 1, argv, nullptr);
        }
      }
    }
    if (req->promiseRef != nullptr) {
      napi_delete_reference(env, req->promiseRef);
    }
    delete req;
    return;
  }

  Capture *cap = static_cast<Capture *>(data);
  if (cap == nullptr) {
    return;
  }
  if (jsCallback != nullptr) {
    napi_value obj = nullptr;
    if (napi_create_object(env, &obj) == napi_ok) {
      setStringProp(env, obj, "kind",
                    kind == PRISM_TSFN_REQUEST_EVENT ? "request" : "response");
      setStringProp(env, obj, "url", cap->url);
      setStringProp(env, obj, "method", cap->method);
      setStringProp(env, obj, "reqHeaders", cap->reqHeaders);
      setStringProp(env, obj, "reqBody", cap->reqBody);
      if (kind == PRISM_TSFN_REQUEST_EVENT) {
        napi_value num = nullptr;
        if (napi_create_int64(env, cap->capturedAtMs, &num) == napi_ok) {
          napi_set_named_property(env, obj, "startedAtMs", num);
        }
      } else {
        setIntProp(env, obj, "reqBodyLength", cap->reqBodyLength);
        setBoolProp(env, obj, "reqTruncated", cap->reqTruncated);
        setStringProp(env, obj, "respHeaders", cap->respHeaders);
        setStringProp(env, obj, "respBody", cap->respBody);
        setIntProp(env, obj, "respBodyLength", cap->respBodyLength);
        setBoolProp(env, obj, "respTruncated", cap->respTruncated);
        setIntProp(env, obj, "statusCode", cap->statusCode);
        setDoubleProp(env, obj, "dnsTiming", cap->dnsTiming);
        setDoubleProp(env, obj, "tcpTiming", cap->tcpTiming);
        setDoubleProp(env, obj, "tlsTiming", cap->tlsTiming);
        setDoubleProp(env, obj, "firstSendTiming", cap->firstSendTiming);
        setDoubleProp(env, obj, "firstReceiveTiming", cap->firstReceiveTiming);
        setDoubleProp(env, obj, "totalFinishTiming", cap->totalFinishTiming);
        setDoubleProp(env, obj, "redirectTiming", cap->redirectTiming);
        napi_value num = nullptr;
        if (napi_create_int64(env, cap->capturedAtMs, &num) == napi_ok) {
          napi_set_named_property(env, obj, "capturedAtMs", num);
        }
      }
      napi_value undefined = nullptr;
      napi_get_undefined(env, &undefined);
      napi_value argv[1] = {obj};
      napi_call_function(env, undefined, jsCallback, 1, argv, nullptr);
    }
  }
  delete cap;
}

/**
 * request 阶段拦截器。只记录 URL / method / 请求头 / 请求体，
 * isModified 置 0 且始终返回 OH_CONTINUE —— 绝不改动请求。
 */
OH_Interceptor_Result prismRequestHandler(OH_Http_Interceptor_Request *request,
                                          OH_Http_Interceptor_Response * ,
                                          int32_t *isModified) {
  if (isModified != nullptr) {
    *isModified = 0;
  }
  if (!tsfnReady() || request == nullptr) {
    return OH_CONTINUE;
  }
  Capture *cap = new (std::nothrow) Capture();
  if (cap == nullptr) {
    return OH_CONTINUE;
  }
  cap->kind = PRISM_TSFN_REQUEST_EVENT;
  cap->capturedAtMs = std::chrono::duration_cast<std::chrono::milliseconds>(
      std::chrono::system_clock::now().time_since_epoch()).count();
  copyLimited(request->url.buffer, request->url.length, MAX_URL_COPY,
              &cap->url, nullptr, nullptr);
  copyLimited(request->method.buffer, request->method.length, MAX_METHOD_COPY,
              &cap->method, nullptr, nullptr);
  appendHeaders(request->headers, MAX_HEADER_COPY, &cap->reqHeaders);
  copyLimited(request->body.buffer, request->body.length, MAX_BODY_COPY,
              &cap->reqBody, &cap->reqBodyLength, &cap->reqTruncated);

  napi_status st = napi_ok;
  {
    std::lock_guard<std::mutex> lock(g_tsfnMutex);
    if (g_tsfn == nullptr) {
      delete cap;
      return OH_CONTINUE;
    }
    st = napi_call_threadsafe_function(g_tsfn, cap, napi_tsfn_nonblocking);
  }
  if (st != napi_ok) {
    delete cap;
  }
  return OH_CONTINUE;
}

/**
 * response 阶段拦截器。记录状态码、响应头、响应体与各阶段耗时，
 * 同样只读：isModified 置 0，返回 OH_CONTINUE。
 */
OH_Interceptor_Result prismHandler(OH_Http_Interceptor_Request *request,
                                   OH_Http_Interceptor_Response *response,
                                   int32_t *isModified) {
  if (isModified != nullptr) {
    *isModified = 0;
  }
  if (!tsfnReady()) {
    return OH_CONTINUE;
  }
  Capture *cap = new (std::nothrow) Capture();
  if (cap == nullptr) {
    return OH_CONTINUE;
  }
  cap->capturedAtMs = std::chrono::duration_cast<std::chrono::milliseconds>(
      std::chrono::system_clock::now().time_since_epoch()).count();

  if (request != nullptr) {
    copyLimited(request->url.buffer, request->url.length, MAX_URL_COPY,
                &cap->url, nullptr, nullptr);
    copyLimited(request->method.buffer, request->method.length, MAX_METHOD_COPY,
                &cap->method, nullptr, nullptr);
    appendHeaders(request->headers, MAX_HEADER_COPY, &cap->reqHeaders);
    copyLimited(request->body.buffer, request->body.length, MAX_BODY_COPY,
                &cap->reqBody, &cap->reqBodyLength, &cap->reqTruncated);
  }
  if (response != nullptr) {
    cap->statusCode = static_cast<int32_t>(response->responseCode);
    appendHeaders(response->headers, MAX_HEADER_COPY, &cap->respHeaders);
    copyLimited(response->body.buffer, response->body.length, MAX_BODY_COPY,
                &cap->respBody, &cap->respBodyLength, &cap->respTruncated);
    const Http_PerformanceTiming &t = response->performanceTiming;
    cap->dnsTiming = t.dnsTiming;
    cap->tcpTiming = t.tcpTiming;
    cap->tlsTiming = t.tlsTiming;
    cap->firstSendTiming = t.firstSendTiming;
    cap->firstReceiveTiming = t.firstReceiveTiming;
    cap->totalFinishTiming = t.totalFinishTiming;
    cap->redirectTiming = t.redirectTiming;
  }

  napi_status st = napi_ok;
  {
    std::lock_guard<std::mutex> lock(g_tsfnMutex);
    if (g_tsfn == nullptr) {
      delete cap;
      return OH_CONTINUE;
    }
    st = napi_call_threadsafe_function(g_tsfn, cap, napi_tsfn_nonblocking);
  }
  if (st != napi_ok) {
    delete cap;
  }
  return OH_CONTINUE;
}

napi_value makeInt(napi_env env, int32_t value) {
  napi_value result = nullptr;
  napi_create_int32(env, value, &result);
  return result;
}

napi_value makeBool(napi_env env, bool value) {
  napi_value result = nullptr;
  napi_get_boolean(env, value, &result);
  return result;
}


/**
 * 被包装的 request 方法：先原样调用原函数拿到 promise，
 * 再把 promise 交给 JS 侧等结果。返回值原样透传，调用方感知不到差异。
 */
napi_value RequestWrapper(napi_env env, napi_callback_info info) {
  void *dataPtr = nullptr;
  size_t argc = 2;
  napi_value argv[2] = {nullptr, nullptr};
  napi_value thisArg = nullptr;
  napi_get_cb_info(env, info, &argc, argv, &thisArg, &dataPtr);
  napi_ref origRef = static_cast<napi_ref>(dataPtr);
  if (origRef == nullptr) {
    napi_value undefined = nullptr;
    napi_get_undefined(env, &undefined);
    return undefined;
  }
  napi_value origFn = nullptr;
  if (napi_get_reference_value(env, origRef, &origFn) != napi_ok || origFn == nullptr) {
    napi_value undefined = nullptr;
    napi_get_undefined(env, &undefined);
    return undefined;
  }

  napi_value result = nullptr;
  napi_call_function(env, thisArg, origFn, argc, argv, &result);

  if (result != nullptr && tsfnReady()) {
    PatchedRequest *req = new (std::nothrow) PatchedRequest();
    if (req != nullptr) {
      req->startedAtMs = std::chrono::duration_cast<std::chrono::milliseconds>(
          std::chrono::system_clock::now().time_since_epoch()).count();
      char buf[4096] = {0};
      size_t len = 0;
      if (argc >= 1 && argv[0] != nullptr &&
          napi_get_value_string_utf8(env, argv[0], buf, sizeof(buf), &len) == napi_ok) {
        req->url.assign(buf, len);
      }
      if (argc >= 2 && argv[1] != nullptr) {
        napi_value methodVal = nullptr;
        if (napi_get_named_property(env, argv[1], "method", &methodVal) == napi_ok &&
            methodVal != nullptr) {
          char mbuf[32] = {0};
          size_t mlen = 0;
          if (napi_get_value_string_utf8(env, methodVal, mbuf, sizeof(mbuf), &mlen) == napi_ok) {
            req->method.assign(mbuf, mlen);
          } else {
            napi_value strVal = nullptr;
            if (napi_coerce_to_string(env, methodVal, &strVal) == napi_ok &&
                napi_get_value_string_utf8(env, strVal, mbuf, sizeof(mbuf), &mlen) == napi_ok) {
              req->method.assign(mbuf, mlen);
            }
          }
        }
        napi_value hdrVal = nullptr;
        if (napi_get_named_property(env, argv[1], "header", &hdrVal) == napi_ok &&
            hdrVal != nullptr) {
          appendJsHeaders(env, hdrVal, MAX_HEADER_COPY, &req->reqHeaders);
        }
      }
      if (napi_create_reference(env, result, 1, &req->promiseRef) == napi_ok) {
        napi_status st = napi_ok;
        {
          std::lock_guard<std::mutex> lock(g_tsfnMutex);
          if (g_tsfn == nullptr) {
            st = napi_closing;
          } else {
            st = napi_call_threadsafe_function(g_tsfn, req, napi_tsfn_nonblocking);
          }
        }
        if (st != napi_ok) {
          napi_delete_reference(env, req->promiseRef);
          delete req;
        }
      } else {
        delete req;
      }
    }
  }
  return result;
}

/**
 * 被包装的 createHttp：先取原始请求对象，只替换它的 request 方法，
 * 其余属性与行为完全保留。
 */
napi_value CreateHttpWrapper(napi_env env, napi_callback_info ) {
  if (g_origCreateHttpRef == nullptr) {
    napi_value undefined = nullptr;
    napi_get_undefined(env, &undefined);
    return undefined;
  }
  napi_value origFn = nullptr;
  if (napi_get_reference_value(env, g_origCreateHttpRef, &origFn) != napi_ok ||
      origFn == nullptr) {
    napi_value undefined = nullptr;
    napi_get_undefined(env, &undefined);
    return undefined;
  }
  napi_value undefinedArg = nullptr;
  napi_get_undefined(env, &undefinedArg);
  napi_value reqObj = nullptr;
  if (napi_call_function(env, undefinedArg, origFn, 0, nullptr, &reqObj) != napi_ok ||
      reqObj == nullptr) {
    napi_value undefined = nullptr;
    napi_get_undefined(env, &undefined);
    return undefined;
  }

  napi_value origRequest = nullptr;
  if (napi_get_named_property(env, reqObj, "request", &origRequest) == napi_ok &&
      origRequest != nullptr) {
    napi_ref origRequestRef = nullptr;
    if (napi_create_reference(env, origRequest, 1, &origRequestRef) == napi_ok) {
      napi_value wrapper = nullptr;
      if (napi_create_function(env, "request", NAPI_AUTO_LENGTH, RequestWrapper,
                               origRequestRef, &wrapper) == napi_ok && wrapper != nullptr) {
        napi_set_named_property(env, reqObj, "request", wrapper);
      } else {
        napi_delete_reference(env, origRequestRef);
      }
    }
  }
  return reqObj;
}

/**
 * 探测 createHttp 是否可写：装一个临时函数确认能替换成功，然后立即还原。
 * 只做能力探测，不改变运行时状态。
 */
napi_value ProbePatchHttp(napi_env env, napi_callback_info ) {
  napi_value out = nullptr;
  napi_create_object(env, &out);
  napi_value mod = nullptr;
  napi_status st = napi_load_module(env, "@ohos.net.http", &mod);
  setBoolProp(env, out, "loadOk", st == napi_ok && mod != nullptr);
  if (st != napi_ok || mod == nullptr) {
    return out;
  }
  napi_value orig = nullptr;
  st = napi_get_named_property(env, mod, "createHttp", &orig);
  setBoolProp(env, out, "getCreateHttp", st == napi_ok && orig != nullptr);
  if (st != napi_ok || orig == nullptr) {
    return out;
  }
  napi_value marker = nullptr;
  napi_create_function(env, "marker", NAPI_AUTO_LENGTH, CreateHttpWrapper, nullptr, &marker);
  napi_status setSt = napi_set_named_property(env, mod, "createHttp", marker);
  if (setSt != napi_ok) {
    napi_value ignored = nullptr;
    napi_get_and_clear_last_exception(env, &ignored);
  }
  setBoolProp(env, out, "setOk", setSt == napi_ok);
  napi_value back = nullptr;
  bool same = false;
  if (napi_get_named_property(env, mod, "createHttp", &back) == napi_ok && back != nullptr) {
    napi_strict_equals(env, back, marker, &same);
  }
  setBoolProp(env, out, "verified", same);
  if (setSt == napi_ok) {
    napi_set_named_property(env, mod, "createHttp", orig);
  }
  return out;
}

// 正式打补丁：先存原函数引用，再把模块上的 createHttp 换成包装函数
napi_value PatchHttp(napi_env env, napi_callback_info ) {
  if (g_patched) {
    return makeInt(env, PRISM_RESULT_OK);
  }
  napi_value mod = nullptr;
  if (napi_load_module(env, "@ohos.net.http", &mod) != napi_ok || mod == nullptr) {
    return makeInt(env, PRISM_ERR_NOT_SUPPORTED);
  }
  napi_value orig = nullptr;
  if (napi_get_named_property(env, mod, "createHttp", &orig) != napi_ok || orig == nullptr) {
    return makeInt(env, PRISM_ERR_NOT_SUPPORTED);
  }
  if (g_origCreateHttpRef == nullptr) {
    if (napi_create_reference(env, orig, 1, &g_origCreateHttpRef) != napi_ok) {
      return makeInt(env, PRISM_ERR_STATE);
    }
  }
  napi_value wrapper = nullptr;
  napi_create_function(env, "createHttp", NAPI_AUTO_LENGTH, CreateHttpWrapper,
                       nullptr, &wrapper);
  napi_status st = napi_set_named_property(env, mod, "createHttp", wrapper);
  if (st != napi_ok) {
    napi_value ignored = nullptr;
    napi_get_and_clear_last_exception(env, &ignored);
    return makeInt(env, PRISM_ERR_NOT_SUPPORTED);
  }
  if (napi_create_reference(env, mod, 1, &g_patchedHttpModuleRef) != napi_ok) {
    napi_value origBack = nullptr;
    if (napi_get_reference_value(env, g_origCreateHttpRef, &origBack) == napi_ok &&
        origBack != nullptr) {
      napi_set_named_property(env, mod, "createHttp", origBack);
    }
    return makeInt(env, PRISM_ERR_STATE);
  }
  g_patched = true;
  return makeInt(env, PRISM_RESULT_OK);
}

// 还原补丁并释放引用。引用必须删干净，否则模块对象无法回收
napi_value RestoreHttp(napi_env env, napi_callback_info ) {
  if (!g_patched || g_origCreateHttpRef == nullptr) {
    return makeInt(env, PRISM_RESULT_OK);
  }
  napi_value orig = nullptr;
  int32_t ret = PRISM_RESULT_OK;
  napi_value mod = nullptr;
  if (napi_get_reference_value(env, g_origCreateHttpRef, &orig) != napi_ok || orig == nullptr) {
    ret = PRISM_ERR_STATE;
  } else if (g_patchedHttpModuleRef == nullptr ||
             napi_get_reference_value(env, g_patchedHttpModuleRef, &mod) != napi_ok ||
             mod == nullptr) {
    ret = PRISM_ERR_STATE;
  } else if (napi_set_named_property(env, mod, "createHttp", orig) != napi_ok) {
    ret = PRISM_ERR_STATE;
  }
  napi_delete_reference(env, g_origCreateHttpRef);
  g_origCreateHttpRef = nullptr;
  if (g_patchedHttpModuleRef != nullptr) {
    napi_delete_reference(env, g_patchedHttpModuleRef);
    g_patchedHttpModuleRef = nullptr;
  }
  g_patched = false;
  return makeInt(env, ret);
}

int32_t optionalGroupId(napi_env env, napi_callback_info info) {
  size_t argc = 1;
  napi_value argv[1] = {nullptr};
  if (napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr) != napi_ok || argc == 0) {
    return PRISM_DEFAULT_GROUP_ID;
  }
  int32_t value = PRISM_DEFAULT_GROUP_ID;
  if (napi_get_value_int32(env, argv[0], &value) == napi_ok && value > 0) {
    return value;
  }
  return PRISM_DEFAULT_GROUP_ID;
}

/**
 * 注册拦截器。先注册只读的 response 阶段，成功后再尝试 request 阶段——
 * 后者是尽力而为，低版本没有相应权限时跳过，不影响主链路。
 */
napi_value Install(napi_env env, napi_callback_info info) {
  if (!ensureApi()) {
    return makeInt(env, PRISM_ERR_NOT_SUPPORTED);
  }
  if (g_installed) {
    return makeInt(env, PRISM_RESULT_OK);
  }
  int32_t groupId = optionalGroupId(env, info);
  g_groupId = groupId;
  g_interceptor.groupId = groupId;
  g_interceptor.stage = OH_STAGE_RESPONSE;
  g_interceptor.type = OH_TYPE_READ_ONLY;
  g_interceptor.handler = prismHandler;
  g_interceptor.enabled = 0;
  int32_t ret = g_api.addReadOnly(&g_interceptor);
  if (ret == PRISM_RESULT_OK) {
    g_installed = true;
  }
  if (g_installed && g_api.addWritable != nullptr) {
    g_interceptorRequest.groupId = groupId;
    g_interceptorRequest.stage = OH_STAGE_REQUEST;
    g_interceptorRequest.type = OH_TYPE_MODIFY_NETWORK_KIT;
    g_interceptorRequest.handler = prismRequestHandler;
    g_interceptorRequest.enabled = 0;
    int32_t retReq = g_api.addWritable(&g_interceptorRequest);
    g_installedRequest = (retReq == PRISM_RESULT_OK);
    if (!g_installedRequest) {
      napi_value ignored = nullptr;
      napi_get_and_clear_last_exception(env, &ignored);
    }
  }
  return makeInt(env, ret);
}

// 启用本组拦截器
napi_value Start(napi_env env, napi_callback_info ) {
  if (!g_installed) {
    return makeInt(env, PRISM_ERR_STATE);
  }
  return makeInt(env, g_api.startAll(g_groupId));
}

// 停用本组拦截器，但保留注册关系
napi_value Stop(napi_env env, napi_callback_info ) {
  if (!g_installed) {
    return makeInt(env, PRISM_RESULT_OK);
  }
  return makeInt(env, g_api.stopAll(g_groupId));
}

/**
 * 彻底摘除：先移除本组拦截器，再 abort threadsafe function。
 * 顺序不能反 —— 反了可能还有拦截回调往已释放的队列里塞数据。
 */
napi_value Remove(napi_env env, napi_callback_info ) {
  if (!g_installed) {
    return makeInt(env, PRISM_RESULT_OK);
  }
  int32_t ret = g_api.removeAll(g_groupId);
  g_installed = false;
  g_installedRequest = false;
  {
    std::lock_guard<std::mutex> lock(g_tsfnMutex);
    if (g_tsfn != nullptr) {
      napi_release_threadsafe_function(g_tsfn, napi_tsfn_abort);
      g_tsfn = nullptr;
    }
  }
  return makeInt(env, ret);
}

/**
 * 注册 JS 回调。队列上限 128，满了直接丢，不阻塞网络线程；
 * 用 unref 让这个队列不阻止事件循环退出。
 */
napi_value SetCallback(napi_env env, napi_callback_info info) {
  size_t argc = 1;
  napi_value argv[1] = {nullptr};
  if (napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr) != napi_ok || argc == 0) {
    return nullptr;
  }
  napi_value name = nullptr;
  napi_create_string_utf8(env, "prism_net_capture", NAPI_AUTO_LENGTH, &name);
  constexpr size_t MAX_TSFN_QUEUE = 128;
  napi_threadsafe_function created = nullptr;
  napi_status st = napi_create_threadsafe_function(
      env, argv[0], nullptr, name, MAX_TSFN_QUEUE, 1, nullptr, nullptr, nullptr,
      onCaptured, &created);
  {
    std::lock_guard<std::mutex> lock(g_tsfnMutex);
    if (g_tsfn != nullptr) {
      napi_release_threadsafe_function(g_tsfn, napi_tsfn_abort);
      g_tsfn = nullptr;
    }
    if (st == napi_ok && created != nullptr) {
      g_tsfn = created;
      napi_unref_threadsafe_function(env, created);
    }
  }
  if (st != napi_ok && created != nullptr) {
    napi_release_threadsafe_function(created, napi_tsfn_abort);
  }
  return nullptr;
}

napi_value IsSupported(napi_env env, napi_callback_info ) {
  return makeBool(env, ensureApi());
}

// 能力等级：能拿到 request 阶段写权限（URL 观测更全）算 26，否则 24
napi_value Capability(napi_env env, napi_callback_info ) {
  if (!ensureApi()) {
    return makeInt(env, 0);
  }
  return makeInt(env, g_api.addWritable != nullptr ? 26 : 24);
}

// 探测 request 阶段只读拦截器是否可用：注册后立即移除，不留痕
napi_value ProbeRequestStage(napi_env env, napi_callback_info ) {
  if (!ensureApi()) {
    return makeInt(env, PRISM_ERR_NOT_SUPPORTED);
  }
  OH_Http_Interceptor probe = {PRISM_DEFAULT_GROUP_ID + 1, OH_STAGE_REQUEST,
                               OH_TYPE_READ_ONLY, prismHandler, 0};
  int32_t ret = g_api.addReadOnly(&probe);
  if (ret == PRISM_RESULT_OK) {
    g_api.removeInterceptor(&probe);
  }
  return makeInt(env, ret);
}

// 模块导出表，JS 侧通过 libprism_net.so 调用这些函数
napi_value Init(napi_env env, napi_value exports) {
  napi_property_descriptor desc[] = {
      {"install", nullptr, Install, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"start", nullptr, Start, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"stop", nullptr, Stop, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"remove", nullptr, Remove, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"setCallback", nullptr, SetCallback, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"isSupported", nullptr, IsSupported, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"capability", nullptr, Capability, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"probeRequestStage", nullptr, ProbeRequestStage, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"probePatchHttp", nullptr, ProbePatchHttp, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"patchHttp", nullptr, PatchHttp, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"restoreHttp", nullptr, RestoreHttp, nullptr, nullptr, nullptr, napi_default, nullptr},
  };
  napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
  return exports;
}

}

EXTERN_C_START
// 模块描述，nm_modname 决定 JS 侧的 import 名
static napi_module prismNetModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "prism_net",
    .nm_priv = ((void *)0),
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterPrismNetModule(void) {
  napi_module_register(&prismNetModule);
}
EXTERN_C_END
