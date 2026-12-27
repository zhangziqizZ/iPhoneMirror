// SPDX-License-Identifier: GPL-3.0-only
//
#include "Transport/LibUsb0Transport.h"

namespace iPhoneMirror::transport {

namespace {
struct LibUsb0Slot {
    std::unique_ptr<QtUsbContext> context;
    QtUsbConnection conn;
};

UsbEndpointSet qt_endpoints_for(const AppleUsbIdentity& identity) {
    return conventional_quicktime_endpoints(identity);
}
}

bool libusb0_installed() noexcept { return true; }
bool libusb0_available() noexcept { return true; }

std::vector<AppleUsbDevice> enumerate_libusb0(bool, bool) {
    QtUsbContext ctx(false);
    return ctx.enumerate();
}
std::optional<AppleUsbDevice> find_libusb0_device(std::string_view serial) {
    QtUsbContext ctx(false);
    AppleUsbIdentity id; id.serial = std::string(serial);
    return ctx.find_apple_device(id, false);
}
std::optional<AppleUsbDevice> find_libusb0_device(const AppleUsbIdentity& identity, bool require_quicktime) {
    QtUsbContext ctx(false);
    return ctx.find_apple_device(identity, require_quicktime);
}
bool can_initialize_libusb0_quicktime_configuration(AppleUsbMatchKind match_kind,
    const AppleUsbDevice&, const UsbEndpointSet&) noexcept {
    return match_kind != AppleUsbMatchKind::None;
}
bool is_libusb0_quicktime_configuration_active(const AppleUsbDevice& device) noexcept {
    return device.quicktime_active();
}
bool is_libusb0_invalid_configuration_claim(int result, std::string_view) noexcept {
    return result == -5 || result == -4; // LIBUSB_ERROR_NOT_FOUND / NO_DEVICE
}
UsbEndpointSet parse_libusb0_quicktime_configuration(std::span<const std::uint8_t> descriptor,
    std::uint8_t expected_configuration) noexcept {
    UsbEndpointSet result;
    if (descriptor.size() < 9 || descriptor[0] < 9) return result;
    std::size_t pos = 0;
    bool interface_match = false;
    while (pos + 2 <= descriptor.size()) {
        const std::uint8_t len = descriptor[pos];
        const std::uint8_t type = descriptor[pos + 1];
        if (len < 2 || pos + len > descriptor.size()) break;
        if (type == 0x02 && len >= 6) { // INTERFACE
            interface_match = descriptor[pos + 5] >= 1; // 粗筛，下面端点判 bulk
            (void)expected_configuration;
        } else if (type == 0x05 && len >= 7 && interface_match) { // ENDPOINT
            const std::uint8_t addr = descriptor[pos + 2];
            const std::uint8_t attr = descriptor[pos + 3] & 0x03;
            const std::uint16_t maxp = static_cast<std::uint16_t>(descriptor[pos + 4] | (descriptor[pos + 5] << 8));
            if (attr == 2) { // bulk
                if (addr & 0x80) { result.bulk_in = addr; result.bulk_in_packet_size = maxp; }
                else { result.bulk_out = addr; result.bulk_out_packet_size = maxp; }
            }
        }
        pos += len;
    }
    if (result.bulk_in && result.bulk_out) return result;
    return conventional_quicktime_endpoints(AppleUsbIdentity{});
}

LibUsb0Connection::~LibUsb0Connection() { close(); }
LibUsb0Connection::LibUsb0Connection(LibUsb0Connection&& other) noexcept
    : handle_(other.handle_), endpoints_(other.endpoints_), claimed_(other.claimed_),
      active_identity_retained_(other.active_identity_retained_),
      active_topology_(std::move(other.active_topology_)), active_serial_(std::move(other.active_serial_)) {
    other.handle_ = nullptr; other.claimed_ = false; other.active_identity_retained_ = false;
}
LibUsb0Connection& LibUsb0Connection::operator=(LibUsb0Connection&& other) noexcept {
    if (this != &other) {
        close();
        handle_ = other.handle_; endpoints_ = other.endpoints_; claimed_ = other.claimed_;
        active_identity_retained_ = other.active_identity_retained_;
        active_topology_ = std::move(other.active_topology_);
        active_serial_ = std::move(other.active_serial_);
        other.handle_ = nullptr; other.claimed_ = false; other.active_identity_retained_ = false;
    }
    return *this;
}

bool LibUsb0Connection::enable_quicktime_configuration(const std::string& serial) {
    QtUsbContext ctx(false);
    return QtUsbConnection::enable_quicktime_configuration(ctx, serial);
}
bool LibUsb0Connection::enable_quicktime_configuration(const AppleUsbIdentity& identity) {
    QtUsbContext ctx(false);
    return QtUsbConnection::enable_quicktime_configuration(ctx, identity, {}).acknowledged;
}
bool LibUsb0Connection::disable_quicktime_configuration(const std::string& serial) {
    QtUsbContext ctx(false);
    AppleUsbIdentity id; id.serial = serial;
    return QtUsbConnection::disable_quicktime_configuration(ctx, id);
}
bool LibUsb0Connection::disable_quicktime_configuration(const AppleUsbIdentity& identity) {
    QtUsbContext ctx(false);
    return QtUsbConnection::disable_quicktime_configuration(ctx, identity);
}
bool LibUsb0Connection::reconnect_normal_device(const AppleUsbIdentity&) { return false; }

LibUsb0Connection LibUsb0Connection::open_quicktime(const std::string& serial) {
    AppleUsbIdentity id; id.serial = serial;
    return open_quicktime(id, {});
}
LibUsb0Connection LibUsb0Connection::open_quicktime(const AppleUsbIdentity& identity,
    LibUsb0QuickTimeOpenOptions options) {
    auto slot = std::make_unique<LibUsb0Slot>();
    slot->context = std::make_unique<QtUsbContext>(false);
    slot->conn = QtUsbConnection::open_quicktime(*slot->context, identity,
        options.allow_conventional_fallback, options.stop_token);
    LibUsb0Connection out;
    out.handle_ = reinterpret_cast<usb_dev_handle*>(slot.release());
    out.endpoints_ = qt_endpoints_for(identity);
    out.claimed_ = true;
    out.remember_active_identity(identity);
    return out;
}

std::size_t LibUsb0Connection::read(std::span<std::uint8_t> destination, unsigned timeout_ms) {
    if (!handle_ || !claimed_) return 0;
    return reinterpret_cast<LibUsb0Slot*>(handle_)->conn.read(destination, timeout_ms);
}
void LibUsb0Connection::write(std::span<const std::uint8_t> source, unsigned timeout_ms) {
    if (!handle_ || !claimed_) return;
    reinterpret_cast<LibUsb0Slot*>(handle_)->conn.write(source, timeout_ms);
}
void LibUsb0Connection::clear_halt() {
    if (handle_) reinterpret_cast<LibUsb0Slot*>(handle_)->conn.clear_halt();
}
void LibUsb0Connection::recover_handshake() {
    if (handle_) reinterpret_cast<LibUsb0Slot*>(handle_)->conn.recover_handshake();
}
bool LibUsb0Connection::request_normal_configuration() {
    if (!handle_) return false;
    return reinterpret_cast<LibUsb0Slot*>(handle_)->conn.request_normal_configuration();
}
void LibUsb0Connection::cancel_pending_io() noexcept {
    if (handle_) reinterpret_cast<LibUsb0Slot*>(handle_)->conn.cancel_pending_io();
}
void LibUsb0Connection::clear_io_cancellation() noexcept {
    if (handle_) reinterpret_cast<LibUsb0Slot*>(handle_)->conn.clear_io_cancellation();
}
void LibUsb0Connection::close() noexcept { close_unlocked(); }
void LibUsb0Connection::close_unlocked() noexcept {
    if (handle_) {
        auto* slot = reinterpret_cast<LibUsb0Slot*>(handle_);
        slot->conn.close();
        delete slot;
        handle_ = nullptr;
    }
    claimed_ = false;
}
void LibUsb0Connection::remember_active_identity(const AppleUsbIdentity& identity) noexcept {
    active_serial_ = identity.serial;
    active_topology_ = identity.topology_id;
    active_identity_retained_ = true;
}

AppleUsbIdentity make_apple_usb_identity(const AppleUsbDevice& device) noexcept {
    AppleUsbIdentity id;
    id.serial = device.serial;
    id.topology_id = device.topology_id;
    id.original_product_id = device.product_id;
    id.expected_quicktime_configuration = device.quicktime_endpoints.configuration;
    return id;
}
bool apple_usb_serial_equal(std::string_view a, std::string_view b) noexcept { return a == b; }

} // namespace iPhoneMirror::transport

namespace iPhoneMirror::transport {
UsbEndpointSet conventional_quicktime_endpoints(
    const AppleUsbIdentity& identity) noexcept {
    if (identity.expected_quicktime_configuration == 0) return {};
    return {
        .configuration = identity.expected_quicktime_configuration,
        .interface_number = 2,
        .alternate_setting = 0,
        .bulk_in = 0x86,
        .bulk_out = 0x05,
        .bulk_in_packet_size = 512,
        .bulk_out_packet_size = 512,
    };
}
}

namespace iPhoneMirror::transport {
namespace {
std::string normalize(std::string_view source) {
    std::string value(source);
    const auto embedded_null = value.find('\0');
    if (embedded_null != std::string::npos) {
        if (!std::all_of(value.begin() + static_cast<std::ptrdiff_t>(embedded_null),
                value.end(), [](char ch) { return ch == '\0'; })) {
            return {};
        }
        value.resize(embedded_null);
    }
    while (!value.empty() && std::isspace(static_cast<unsigned char>(value.back())))
        value.pop_back();
    std::size_t leading{};
    while (leading < value.size() &&
        std::isspace(static_cast<unsigned char>(value[leading]))) ++leading;
    if (leading != 0) value.erase(0, leading);
    if (value.size() == 24 && value.find('-') == std::string::npos && value.find('&') == std::string::npos) {
        value.insert(8, "-");
    }
    std::transform(value.begin(), value.end(), value.begin(),
        [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return value;
}
}
AppleUsbSelection select_apple_usb_device(
    std::span<const AppleUsbDevice> devices, const AppleUsbIdentity& identity,
    bool require_quicktime) noexcept {
    AppleUsbSelection result;
    std::optional<std::size_t> serial_index;
    std::optional<std::size_t> serial_topology_index;
    std::size_t serial_topology_matches{};
    std::optional<std::size_t> topology_index;

    for (std::size_t index{}; index < devices.size(); ++index) {
        const auto& device = devices[index];
        if (require_quicktime && !device.quicktime_configuration) continue;
        const bool serial_match = !identity.serial.empty() &&
            apple_usb_serial_equal(device.serial, identity.serial);
        const bool topology_match = !identity.topology_id.empty() &&
            device.topology_id == identity.topology_id;
        bool candidate_serial_available{};
        try {
            candidate_serial_available = !normalize(device.serial).empty();
        } catch (...) {}
        if (serial_match) {
            ++result.serial_matches;
            serial_index = index;
            if (topology_match) {
                ++serial_topology_matches;
                serial_topology_index = index;
            }
        }
        // A physical-port fallback only bridges a descriptor whose serial is
        // temporarily unreadable. A known, different serial is authoritative
        // and must never be rebound to this capture session.
        if (topology_match && !candidate_serial_available) {
            ++result.topology_matches;
            topology_index = index;
        }
    }

    if (result.serial_matches == 1) {
        result.index = serial_index;
        result.match_kind = AppleUsbMatchKind::Serial;
        return result;
    }
    if (result.serial_matches > 1) {
        if (serial_topology_matches == 1) {
            result.index = serial_topology_index;
            result.match_kind = AppleUsbMatchKind::Serial;
        } else {
            result.ambiguous = true;
        }
        return result;
    }
    if (result.topology_matches == 1) {
        result.index = topology_index;
        result.match_kind = AppleUsbMatchKind::Topology;
        return result;
    }
    result.ambiguous = result.topology_matches > 1;
    return result;
}
}

namespace iPhoneMirror::transport {
bool is_libusb0_device_available(std::string_view) { return false; }
}
