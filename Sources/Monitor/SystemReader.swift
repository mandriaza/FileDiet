import Darwin
import Foundation

/// Leituras diretas do kernel (sem processos externos): CPU, memória e pressão de memória.
enum SystemReader {
    static func cpuTicks() -> CPUTicks? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let r = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard r == KERN_SUCCESS, let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        var t = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
        let stride = Int(CPU_STATE_MAX)
        for c in 0..<Int(cpuCount) {
            t.user &+= UInt64(UInt32(bitPattern: info[c * stride + Int(CPU_STATE_USER)]))
            t.system &+= UInt64(UInt32(bitPattern: info[c * stride + Int(CPU_STATE_SYSTEM)]))
            t.idle &+= UInt64(UInt32(bitPattern: info[c * stride + Int(CPU_STATE_IDLE)]))
            t.nice &+= UInt64(UInt32(bitPattern: info[c * stride + Int(CPU_STATE_NICE)]))
        }
        return t
    }

    static func memory() -> MemoryStats? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &stats) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return nil }
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let pages = VMPages(pageSize: UInt64(pageSize), internalPages: UInt64(stats.internal_page_count),
                            purgeable: UInt64(stats.purgeable_count), wired: UInt64(stats.wire_count),
                            compressed: UInt64(stats.compressor_page_count))
        return MonitorMath.memory(pages, total: ProcessInfo.processInfo.physicalMemory, pressureLevel: pressureLevel())
    }

    /// 1 = normal, 2 = moderada, 4 = crítica.
    static func pressureLevel() -> Int {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return 1 }
        return Int(level)
    }
}
