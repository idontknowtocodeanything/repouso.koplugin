-- Substituto do ffi/util do KOReader para os testes, com fork de verdade
-- (Linux): o processo filho tem memória própria, como no Kindle. Mesmas
-- funções que o Repouso usa: runInSubProcess, isSubProcessDone,
-- getNonBlockingReadSize, readAllFromFD, writeToFD, terminateSubProcess.
local ffi = require("ffi")
pcall(ffi.cdef, [[
int fork(void);
int pipe(int fds[2]);
int close(int fd);
long read(int fd, void *buf, unsigned long n);
long write(int fd, const void *buf, unsigned long n);
int waitpid(int pid, int *status, int options);
int kill(int pid, int sig);
void _exit(int status);
int ioctl(int fd, unsigned long req, ...);
int usleep(unsigned int usec);
]])
local C = ffi.C
local FIONREAD, WNOHANG = 0x541B, 1

local U = { forks = 0 }

function U.runInSubProcess(func, with_pipe)
    local fds = ffi.new("int[2]")
    if with_pipe and C.pipe(fds) ~= 0 then return nil end
    local pid = C.fork()
    if pid < 0 then return nil end
    if pid == 0 then
        if with_pipe then C.close(fds[0]) end
        pcall(func, 0, with_pipe and fds[1] or nil)
        C._exit(0)
    end
    U.forks = U.forks + 1
    if with_pipe then C.close(fds[1]); return pid, fds[0] end
    return pid
end

function U.isSubProcessDone(pid, wait)
    local st = ffi.new("int[1]")
    local r = C.waitpid(pid, st, wait and 0 or WNOHANG)
    return r ~= 0 -- pid recolhido (ou erro: não existe mais)
end

function U.getNonBlockingReadSize(fd)
    local n = ffi.new("int[1]")
    if C.ioctl(fd, FIONREAD, n) ~= 0 then return 0 end
    return n[0]
end

function U.readAllFromFD(fd)
    local chunks, buf = {}, ffi.new("char[4096]")
    while true do
        local n = C.read(fd, buf, 4096)
        if n <= 0 then break end
        chunks[#chunks + 1] = ffi.string(buf, n)
    end
    C.close(fd)
    return table.concat(chunks)
end

function U.writeToFD(fd, data, close_fd)
    local pos = 0
    while pos < #data do
        local n = C.write(fd, ffi.cast("const char *", data) + pos, #data - pos)
        if n <= 0 then break end
        pos = pos + n
    end
    if close_fd then C.close(fd) end
    return pos
end

function U.terminateSubProcess(pid)
    C.kill(pid, 15)
end

function U.sleep(ms) C.usleep(ms * 1000) end

return U
