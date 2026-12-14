pub fn exportC() void {
    if (!@inComptime()) {
        unreachable;
    }
}
