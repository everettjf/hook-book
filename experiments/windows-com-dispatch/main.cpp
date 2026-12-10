#include <windows.h>
#include <objbase.h>
#include <cstdio>

static const IID iid_score = {0xb1344a3e, 0x916d, 0x42aa, {0x92, 0x35, 0x11, 0x22, 0x43, 0x32, 0x20, 0x01}};
static const IID iid_status = {0xb1344a3e, 0x916d, 0x42aa, {0x92, 0x35, 0x11, 0x22, 0x43, 0x32, 0x20, 0x02}};

struct IScore : IUnknown {
    virtual HRESULT STDMETHODCALLTYPE Score(LONG value, LONG *result) = 0;
};

struct IStatus : IUnknown {
    virtual HRESULT STDMETHODCALLTYPE Status(LONG *result) = 0;
};

struct Counts {
    unsigned direct = 0;
    unsigned wrapped = 0;
    unsigned providers_destroyed = 0;
    unsigned wrappers_destroyed = 0;
};

class ScoreObject final : public IScore, public IStatus {
public:
    explicit ScoreObject(Counts &counts, IScore *backing = nullptr)
        : counts_(counts), backing_(backing) {
        if (backing_) {
            backing_->AddRef();
        }
    }

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void **object) override {
        if (!object) {
            return E_POINTER;
        }
        *object = nullptr;
        if (IsEqualIID(iid, IID_IUnknown)) {
            *object = static_cast<IUnknown *>(static_cast<IScore *>(this));
        } else if (IsEqualIID(iid, iid_score)) {
            *object = static_cast<IScore *>(this);
        } else if (IsEqualIID(iid, iid_status)) {
            *object = static_cast<IStatus *>(this);
        } else {
            return E_NOINTERFACE;
        }
        AddRef();
        return S_OK;
    }

    ULONG STDMETHODCALLTYPE AddRef() override {
        return ++refs_;
    }

    ULONG STDMETHODCALLTYPE Release() override {
        const ULONG remaining = --refs_;
        if (!remaining) {
            delete this;
        }
        return remaining;
    }

    HRESULT STDMETHODCALLTYPE Score(LONG value, LONG *result) override {
        if (backing_) {
            ++counts_.wrapped;
            return backing_->Score(value, result);
        }
        ++counts_.direct;
        if (!result) {
            return E_POINTER;
        }
        *result = value * 2;
        return S_OK;
    }

    HRESULT STDMETHODCALLTYPE Status(LONG *result) override {
        if (!result) {
            return E_POINTER;
        }
        *result = 13;
        return S_OK;
    }

private:
    ~ScoreObject() {
        if (backing_) {
            backing_->Release();
            ++counts_.wrappers_destroyed;
        } else {
            ++counts_.providers_destroyed;
        }
    }

    ULONG refs_ = 1;
    Counts &counts_;
    IScore *backing_;
};

static int exercise() {
    Counts counts;
    IScore *provider = new ScoreObject(counts);
    void *status_pointer = nullptr;
    void *score_identity = nullptr;
    void *status_identity = nullptr;
    void *provider_identity = nullptr;
    void *unsupported = nullptr;

    LONG baseline = 0, observed = 0, direct = 0, control = 0, restored = 0;
    const bool baseline_ok = provider->Score(3, &baseline) == S_OK;
    IScore *wrapper = new ScoreObject(counts, provider);
    const bool described = wrapper->QueryInterface(iid_status, &status_pointer) == S_OK;
    IStatus *status = static_cast<IStatus *>(status_pointer);
    const bool identity_ok = described &&
        wrapper->QueryInterface(IID_IUnknown, &score_identity) == S_OK &&
        status->QueryInterface(IID_IUnknown, &status_identity) == S_OK &&
        provider->QueryInterface(IID_IUnknown, &provider_identity) == S_OK &&
        score_identity == status_identity && score_identity != provider_identity;
    const bool distinct_provider = provider_identity && score_identity && score_identity != provider_identity;
    const bool rejected = wrapper->QueryInterface(IID_IClassFactory, &unsupported) == E_NOINTERFACE &&
        unsupported == nullptr;

    const bool wrapped_ok = wrapper->Score(3, &observed) == S_OK;
    const bool direct_ok = provider->Score(3, &direct) == S_OK;
    const bool control_ok = described && status->Status(&control) == S_OK;
    const bool error_preserved = wrapper->Score(3, nullptr) == E_POINTER;
    if (unsupported) static_cast<IUnknown *>(unsupported)->Release();
    if (provider_identity) static_cast<IUnknown *>(provider_identity)->Release();
    if (status_identity) static_cast<IUnknown *>(status_identity)->Release();
    if (score_identity) static_cast<IUnknown *>(score_identity)->Release();
    if (status) status->Release();
    wrapper->Release();
    const bool wrapper_gone = counts.wrappers_destroyed == 1 && counts.providers_destroyed == 0;
    const bool restored_ok = provider->Score(3, &restored) == S_OK;
    provider->Release();

    std::printf("baseline=%ld wrapped=%ld direct=%ld control=%ld after_release=%ld\n",
        baseline, observed, direct, control, restored);
    std::printf("canonical_identity=%d distinct_provider=%d unsupported=%d error_preserved=%d\n",
        identity_ok, distinct_provider, rejected, error_preserved);
    std::printf("provider_calls=%u wrapper_calls=%u wrapper_destroyed=%u provider_destroyed=%u\n",
        counts.direct, counts.wrapped, counts.wrappers_destroyed, counts.providers_destroyed);
    return !(baseline_ok && wrapped_ok && direct_ok && control_ok && restored_ok &&
        baseline == 6 && observed == 6 && direct == 6 && control == 13 && restored == 6 &&
        identity_ok && rejected && error_preserved && wrapper_gone &&
        counts.direct == 5 && counts.wrapped == 2 && counts.providers_destroyed == 1);
}

int main() {
    const HRESULT apartment = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    if (FAILED(apartment)) {
        std::fprintf(stderr, "CoInitializeEx failed: %#lx\n", static_cast<unsigned long>(apartment));
        return 1;
    }
    std::puts("apartment=STA deployment=in-process");
    const int result = exercise();
    CoUninitialize();
    return result;
}
