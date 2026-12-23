// Run one kernel of an xclbin from user space with the XRT native C++ API.
// The kernel is expected to take (input buffer, output buffer, word count) and
// to copy input to output. Change the argument list to match your kernel.
//
//   xrt_copy <file.xclbin> <kernel name>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <exception>
#include <numeric>
#include <string>
#include <vector>

#include "xrt/xrt_bo.h"
#include "xrt/xrt_device.h"
#include "xrt/xrt_hw_context.h"
#include "xrt/xrt_kernel.h"
#include "xrt/experimental/xrt_xclbin.h"

int main(int argc, char **argv)
{
    if (argc != 3) {
        std::fprintf(stderr, "usage: %s <file.xclbin> <kernel>\n", argv[0]);
        return 2;
    }
    constexpr uint32_t words = 4096;
    constexpr size_t bytes = words * sizeof(uint32_t);

    try {
        xrt::device device{0};
        xrt::xclbin xclbin{std::string{argv[1]}};
        device.register_xclbin(xclbin);
        xrt::hw_context context{device, xclbin.get_uuid()};
        xrt::kernel kernel{context, argv[2]};

        // group_id(i) names the memory bank that argument i is wired to
        xrt::bo in{device, bytes, static_cast<xrt::memory_group>(kernel.group_id(0))};
        xrt::bo out{device, bytes, static_cast<xrt::memory_group>(kernel.group_id(1))};

        std::vector<uint32_t> tx(words), rx(words);
        std::iota(tx.begin(), tx.end(), 1u);
        in.write(tx.data());
        in.sync(XCL_BO_SYNC_BO_TO_DEVICE);

        auto run = kernel(in, out, words);
        if (run.wait(std::chrono::milliseconds{1000}) != ERT_CMD_STATE_COMPLETED) {
            std::fprintf(stderr, "kernel did not complete\n");
            return 1;
        }

        out.sync(XCL_BO_SYNC_BO_FROM_DEVICE);
        out.read(rx.data());
        std::printf("%s\n", rx == tx ? "PASS" : "FAIL");
        return rx == tx ? 0 : 1;
    } catch (const std::exception &e) {
        std::fprintf(stderr, "XRT: %s\n", e.what());
        return 1;
    }
}
