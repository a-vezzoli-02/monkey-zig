const String = []const u8;
const OutOfMemory = error{OutOfMemory};

pub fn OOM(t: type) type {
    return OutOfMemory!t;
}
