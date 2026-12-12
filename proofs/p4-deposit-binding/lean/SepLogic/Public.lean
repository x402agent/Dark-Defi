module

public import Iris.BI
public import Iris.Algebra.DFrac
public import Iris.Algebra.Frac
public import Iris.Std.Namespaces
public import SepLogic.Pure
public import Init.Data.Rat.Basic

@[expose] public section

/-!
# Public specification vocabulary

Use this vocabulary to describe what Rust functions require and guarantee about
values, memory and access rights. `Value` denotes a Rust value, `Ptr` a pointer,
and `Ty` a description of storage and value validity. `PROP` is the type of claims
about ownership and permissions. Naming a function or writing a contract does
not establish that the function satisfies that contract.

The vocabulary is a language for stating contracts. Its fields are parameters with no law
assumed. A client reasons with the laws of the connectives below and with the definitions
written out here, which is enough to combine contracts whose claims match. For relations
between fields, import `SepLogic.PublicLaws` and take the needed law families, or `VocabLaws`,
as explicit premises. Those laws include share splitting, reuse of shared claims and update
composition. They do not follow from an arbitrary `Vocab`. A contract is proved privately
against the client program, where every field has its meaning; using a conditional contract
also requires a proof of its law premises. Each docstring describes the intended meaning;
where it names a law family, that family supplies the stated relations as explicit premises.

For example, `pointsTo p τ v` owns a cell at `p` containing the encoding of `v`
at type `τ`. These claims combine with ordinary mathematical facts:

- `P ∗ Q` means that both claims hold with separate access rights; exclusive
  ownership of the same memory cannot be used twice.
- `P -∗ Q` is a capability that consumes the rights described by `P` to obtain
  those described by `Q`, like handing back a borrow before regaining access.
- `⌊condition⌋` states an ordinary fact without granting memory access.
- `emp` requires and supplies no access rights. It does not mean that the
  program has no live allocations.

The names containing `retag` describe the borrowing step that can refresh
reference or owning-pointer permissions when a value is reborrowed or passed
to a function. Pointer provenance may change while addresses and bytes stay
the same. `retaggable`, `retaggableBack` and `retaggableWithLoans` are conditions on every valid
value of a type, and `retag` is a claim about the step on one value, at a result condition of
its own. `retagMut` is the condition for mutable references to a pointee type, sized or not. It
has two halves: a pointer whose pointee is owned whole is, with its metadata, a valid value of
the reference type; and `retaggableWithLoans` holds at the ownership `mutOwn`, which keeps the
lender's pointer, the fact `deallocDerived` between it and the reference, and the way back of
the bytes (`bytesBack`).
`upd P` states that the access rights at hand can be rearranged into `P`
without further Rust code, as a lender's are when a borrow ends. It is not `P`.

`withinAllocation` gives the address range of the allocation a pointer is derived from, and
`sameAddressAndAllocation` relates two pointers that differ at most in their access permissions.

The constructors cover integers, floats, booleans, thin raw pointers, unit and array
types, slice pointers, structs, tuples, enums and union values. Other types are
named through function signatures (`fnArgTys`, `fnArgTy`, `fnRetTy`), sized source fields
(`field`) or the sized fields of an enum's variants (`variantField`), such as the
`Self` in a constructor's `Option<Self>` or `Result<Self, E>`. A missing field
has no type or offset; `field` and `variantField` return `none`.
A `fn` pointer is the pointer of a callable (`fnPtr`), whose behaviour and
convention a contract states with `wp_call` and `fnConvention` at its identity.
A contract states what the end of a borrow restores as a capability ending in `upd`.
A contract that lets a callee dereference a reference while it holds only some claim, such as a
caller-chosen ownership of the pointee, states that the claim keeps the pointee alive with
`keepsDereferenceable`.

Each thread has its own `errno`. `errno v` says what the calling thread's `errno` holds, and a
contract of a function that may set it, such as a call into the C library or a math function,
gives that claim back at the new value. `errnoAt p` gives its address.

A shared reference to interior-mutable storage, an alias of its owner (`unsafeCellAlias`), is
retagged and reborrowed without access to the bytes. A contract for such a step takes a claim
that shows them live, with `vouchesLive` of that claim as a premise. `liveShare` is a share of
the liveness of the allocation that holds a cell's storage, without owning its contents: a
contract stated for every share takes it and gives it back. `alwaysLive` is that claim at the
discarded share, with which the storage stays allocated as a static's storage does. At a
known layout with positive alignment, `LivenessLaws.live_vouches` shows that `alwaysLive`
vouches for the storage. `allocationAlwaysLive` says only that the allocation a pointer is
derived from is never freed.

Exposing a pointer's provenance (`p as usize`) lets a later integer-to-pointer cast take it up
again. `hasProvenance` and `exposed` say that a pointer has provenance and that it has been
exposed. `wp_call_exposing` is a call that tells its caller which pointer it exposed, and
`wp_call_with_exposed` is a call whose cast the caller directs to such a pointer. `CallLaws`
permits forgetting the observed pointer of an exposing call to obtain an ordinary call;
it supplies no such conversion for a directed call. `PointerLaws.offset_exposure` transports
exposure between a pointer and its offsets, and `PointerLaws.bare_exposure` supplies it for a
pointer without provenance.

Owned buffers keep their allocation right separate from their contents: `globalAlloc`
states it at the allocation pointer, and `globalDealloc` at a pointer through which the block
can be deallocated, that pointer or one derived from it. `pointsToAny` describes spare capacity
without asserting that its bytes are initialised. A contract returning an owned buffer retains
both its allocation right and contents; byte ownership alone does not supply a right to free it.
`deallocDerived` says that a pointer is another or was reborrowed from it, with no reborrow on
the way that a function made of a reference passed to it in a call that is still running. A
contract can state it between the pointer an allocator returned and the pointer of a `Box` in
that allocator.

Threads share memory through atomic operations. An atomic store, compare-exchange or
read-modify-write, and an atomic load at an ordering other than `Relaxed`, passes a check that
its pointer is into no read-only global (`atomicWritable`) and no memory the C library keeps
for itself (`apartFromLibraryBlocks`). A `Relaxed` load passes no such check. A contract can
take the location of an atomic operation as an `atomicUpdate`, which hands the operation the
memory for the one step it runs and takes it back changed. The model runs every atomic
operation as one indivisible step, whatever its memory ordering, so a store, compare-exchange
or read-modify-write is stated at `Relaxed` as at `SeqCst`, and a load differs only by that
check. This is a limit of the model: a contract says nothing of what a weaker ordering allows
on hardware.

Pointer arithmetic states its safety conditions with `inBounds`, the check of `ptr::offset` and
`add`, and `offsetFrom`, the checks of `offset_from`.

Calls into the C library and the operating system are requests (`request`): an operation with
its arguments (`Request`), which the system answers with a value of the operation's own type
(`Request.Answer`). Blocks of the C library's heap are separate from the global allocator's:
`cHeapBlock` is the right to give one back with `free`, at the size and the alignment the block
was allocated at, `cHeap` is that right at some alignment together with the block's bytes, and
`free` takes `cFreeable`.

The process's environment variables are held in shares (`environment`): `getenv` reads with any
share, and a contract of it states the share given back. `libcVersionAnswered` names a version
string the C library may report. `fileSystemKernel` holds the record of the operations made so
far that the program's I/O contract records, on a system that answers as a model of the operating
system's kernel does, one that keeps a file system, with that file system in one state the claim
does not name. `fileDescriptor` holds that record too, with a descriptor open for reading on a
regular file, the file's bytes and the descriptor's offset. `openableFile` holds it before the
file is opened, with the path and the flags of an `open` that the system answers with such a
descriptor; it assumes that the `open` does not fail for want of a free descriptor or of memory,
and a program gets a `fileDescriptor` from it once at most.

`refCells` says that every byte a shared reference covers is inside an `UnsafeCell`, as for
`&Cell<T>` at any `T`, and `refLayout` ties a reference type to a type with its pointee's layout.
A contract generic in the pointee uses them to keep an interior-mutability alias
(`unsafeCellAlias`) across a reborrow without asking for a share of the bytes.

`noArgumentBorrow` says, across storage of a size other than zero, that a pointer was derived
from another with no borrow of a function's argument on the way, as the reference returned by
`fn get<'a>(h: &&'a Cell<u8>) -> &'a Cell<u8> { *h }` is from the one stored behind `h`.

`cellRange` says that a range of the bytes a shared reference covers is inside an `UnsafeCell`,
as the `Cell<usize>` field of a struct is. A contract generic in the other fields uses it to
keep interior-mutable access to that range (`unsafeCellAlias`) across a reborrow of the whole.

`vtableLayout vp size align` says that the program has a vtable at `vp` and gives the size and
alignment that vtable records, the numbers `core::intrinsics::vtable_size` and `vtable_align`
read. Unlike `vtable`, it asks for no destructor entry.

Threads share memory through invariants: `invariant N P` keeps `P` for every thread under a name
`N` the caller chooses, such as a share of bytes that any thread may read or a counter that
atomic operations change. `readOnlyBytes p align bytes` says that a run of bytes stays readable by
every thread for the rest of the program, as the text of a static error message does.

`nonGlobal p` says that the allocation `p` points into is not a global one, as a local's and a
heap block are not: a contract for an atomic load can take it beside a share of the location.
Beside `upd`, two more claims say that `P` can be reached without executing Rust code:
`basicUpd P` from the claims at hand alone, with nothing of memory's bookkeeping, which `upd P`
reads, and `invariantUpd P` possibly by briefly opening invariants among them, from a moment at
which every invariant is closed. A contract takes one from its caller or gives one beside what
it returns.

`threadJoinable` is the right to join or detach a thread, with the record that the thread was
created. `runningThread` is the ID of the thread that makes a contract's calls, which a contract
of a join of another thread tells apart from the thread it joins. `threadKey` is a share of a
live `pthread` key, which any number of threads and modules may hold, `threadKeyValues` is the
running thread's value for every key, and `threadKeysNext` is the key that the model's next
`pthread_key_create` makes.

Thread-local statics have one copy per thread (`threadLocalAt`). `threadDtors` and
`dtorsCallable` describe the destructors the running thread calls at its exit.

A ghost variable (`ghostVar`) is an integer that exists only in the proof: it is kept beside the
program's memory, not in it. A contract states with it how far a protocol has got, such as
whether a static that is written once has been set, in shares or as a claim that is never used
up. `basicUpd` makes a variable and changes the value of one held whole.

Conventions for reading and writing values:

- `tupleVal` lists a struct's or tuple's fields in declaration order, every
  field included. Each field's value has its own type's shape: a fieldless
  unit-like field such as `()` or `PhantomData` is `unitVal`, but a zero-sized
  field with structure keeps it. Array values are `tupleVal`s of their
  elements, so `[(); 2]` is `tupleVal [unitVal, unitVal]`.
- `variantVal` takes the variant's Rust discriminant, not its index
  (`Ordering::Less` is `variantVal (-1) unitVal`), and the variant's fields as
  one value: a `tupleVal`, or `unitVal` for a variant without fields.
- Byte contents are initialised bytes without provenance (`List UInt8`). A
  contract states a run of `n` of them as one cell of type
  `arrayTy (intTy false 1) n` holding the `tupleVal` of the byte values. Its
  alignment is 1, and an empty run still says its pointer is valid.
- `Byte` also admits uninitialised bytes and bytes carrying pointer provenance.
  `encodesRaw` and `decodesRaw` retain those bytes; `encodes` remains the simpler
  relation for fully initialised, provenance-free bytes. `pointsToBytes` owns a
  run of such bytes at an alignment, without a type. `StorageLaws.typed_bytes` relates it to
  typed ownership at the matching layout and encoding; `StorageLaws.initialized_bytes`
  equates an initialized byte run at alignment 1 with a typed `u8` array at the same share. A
  `unionVal` lists the byte contents of the union's data chunks, not its source
  fields.
- A global's bytes are stated in the same two forms. `globalBytes` is read-only access to
  initialised bytes without provenance, and `globalRawBytes` to stored bytes of any kind, as a
  static that holds a reference has. A contract can state either access with `globalProtocol`
  too, at the access rule that holds some share of the bytes at the global's address
  (`pointsToBytes`). `GlobalLaws.protocol_bytes` relates the two spellings of `globalBytes`; no
  law family relates those of `globalRawBytes` yet. `globalInitialBytes` is the fact that the
  program gives a global these bytes at the start, which grants no access.
-/

namespace Rust2Lean.Public
open Iris Iris.BI

/-- A Rust function identified by a stable numeric ID, with a readable Rust name. This names
the function without specifying its body, parameters or result. -/
structure RustFn where
  name : String
  id : Int
  deriving DecidableEq, Repr

/-- A Rust static or constant allocation, identified by a stable numeric ID and a readable
description. An anonymous constant is described by its contents. -/
structure RustGlobal where
  name : String
  id : Int
  deriving DecidableEq, Repr

/-- A generic Rust function before its const and type arguments are chosen.
`GVocab.instOf` names the callable obtained at a particular choice of arguments. -/
structure RustBody where
  name : String
  id : Int
  deriving DecidableEq, Repr

/-- A function, trait method or associated type as named in Rust source. The selected const
and type arguments determine the callable or associated type (`GVocab.resolvesTo`,
`GVocab.assocTy`). A trait method can select different implementations for different types. -/
structure RustItem where
  name : String
  id : Int
  deriving DecidableEq, Repr

/-- A named Rust struct, enum or union definition, such as `Scalar`. -/
structure RustTypeName where
  name : String
  id : Int
  deriving DecidableEq, Repr

/-- Calling conventions available to public contracts. `C` and `SysV64` remain distinct even
on targets where they pass arguments alike. -/
inductive CallingConvention where
  | Rust
  | C
  | SysV64
  | Win64
  deriving DecidableEq, Repr

/-- A call either returns a value or unwinds after a panic. A call that never finishes
produces neither outcome. -/
inductive CallOutcome (Value : Type) where
  | returned (value : Value)
  | unwound

/-- An operation of the C library or the operating system that a program asks the system to
carry out, named as C source calls it, with its arguments as values. Descriptors, flags, modes and
offsets are integers, counts of bytes are natural numbers, and a path is the bytes of its C
string without the terminating NUL. No pointer appears: where the call reads memory, the bytes
it reads are the argument, and what it writes to memory is in the answer (`Request.Answer`).

The arguments are those the C library passes to the system, which are not always those the
source writes, and a contract's request is the one the program makes only in this form:

- the mode of `open` and `openat` is the source's, as an `int`, where the flags have `O_CREAT`
  or `O_TMPFILE`, and 0 otherwise, whatever the source passes;
- a vector call (`readv`, `writev`, `preadv`, `pwritev`) is the plain call on its buffers taken
  together, up to Linux's transfer limit `MAX_RW_COUNT = 2147479552` bytes, and only with at most
  1024 buffers (`IOV_MAX`), none longer than `isize::MAX` bytes. With more buffers or a longer
  one the call makes no request of this type. `recvmsg` and `sendmsg` count and take the bytes of
  their buffers up to the same limit.

`RequestLaws.wand` is consequence for every request: `request r P`, with a way to turn `P` of
each answer into `Q` of it, gives `request r Q`. No law family relates `readlink`, `socket`,
`socketpair`, `pipe2`, `bind`, `kill`, `pidfd_open`, `pidfd_send_signal` or `signal` to another
field yet. -/
inductive Request where
  /-- `read(fd, buf, n)`: up to `n` bytes from `fd`; also `readv` into at most 1024 buffers,
  none longer than `isize::MAX` bytes, with `n` the bytes they hold together, or
  `MAX_RW_COUNT = 2147479552` if that is less. -/
  | read (fd : Int) (n : Nat)
  /-- `write(fd, buf, bytes.length)`: `bytes` to `fd`; also `writev` of at most 1024 buffers,
  none longer than `isize::MAX` bytes, with `bytes` the first `MAX_RW_COUNT = 2147479552` bytes
  of the buffers in order, or all of them if they are fewer. -/
  | write (fd : Int) (bytes : List UInt8)
  /-- `open(path, flags, mode)`: `mode` is the source's third argument, as an `int`, where `flags`
  has `O_CREAT` or `O_TMPFILE`, and 0 otherwise. So `open("x", O_RDONLY, 0o644)` is the request
  with mode 0. -/
  | «open» (path : List UInt8) (flags mode : Int)
  /-- `openat(dirfd, path, flags, mode)`, with `mode` as for `open`. -/
  | openat (dirfd : Int) (path : List UInt8) (flags mode : Int)
  /-- `close(fd)`. -/
  | close (fd : Int)
  /-- `lseek(fd, offset, whence)`. -/
  | lseek (fd offset whence : Int)
  /-- `pread64(fd, buf, n, offset)`: up to `n` bytes of `fd` at `offset`; also `preadv`, with its
  buffers as for `readv`. -/
  | pread (fd : Int) (n : Nat) (offset : Int)
  /-- `pwrite64(fd, buf, bytes.length, offset)`: `bytes` to `fd` at `offset`; also `pwritev`, with
  its buffers as for `writev`. -/
  | pwrite (fd : Int) (bytes : List UInt8) (offset : Int)
  /-- `fsync(fd)`. -/
  | fsync (fd : Int)
  /-- `fdatasync(fd)`. -/
  | fdatasync (fd : Int)
  /-- `ftruncate64(fd, length)`. -/
  | ftruncate (fd length : Int)
  /-- `flock(fd, operation)`. -/
  | flock (fd operation : Int)
  /-- `fcntl(fd, cmd, arg)`, `arg` 0 for a command that takes none. -/
  | fcntl (fd cmd arg : Int)
  /-- `ioctl(fd, request, arg)`, for `FIONBIO` with the `int` its argument points to, and for
  `FIOCLEX` and `FIONCLEX` with 0. -/
  | ioctl (fd request arg : Int)
  /-- `isatty(fd)`. -/
  | isatty (fd : Int)
  /-- `dup(fd)`. -/
  | dup (fd : Int)
  /-- `dup2(oldfd, newfd)`. -/
  | dup2 (oldfd newfd : Int)
  /-- `fchmod(fd, mode)`. -/
  | fchmod (fd mode : Int)
  /-- `fchown(fd, owner, group)`. -/
  | fchown (fd owner group : Int)
  /-- `futimens(fd, times)`: the two `timespec`s at `times`, the time of last access and then of
  last modification, each its seconds and nanoseconds, or none for a null `times`. -/
  | futimens (fd : Int) (times : Option (Int × Int × Int × Int))
  /-- `utimensat(dirfd, path, times, flags)` with a path, `times` as for `futimens`. -/
  | utimensat (dirfd : Int) (path : List UInt8) (times : Option (Int × Int × Int × Int))
      (flags : Int)
  /-- `chmod(path, mode)`. -/
  | chmod (path : List UInt8) (mode : Int)
  /-- `chown(path, owner, group)`. -/
  | chown (path : List UInt8) (owner group : Int)
  /-- `lchown(path, owner, group)`. -/
  | lchown (path : List UInt8) (owner group : Int)
  /-- `rename(oldpath, newpath)`. -/
  | rename (oldpath newpath : List UInt8)
  /-- `unlink(path)`. -/
  | unlink (path : List UInt8)
  /-- `rmdir(path)`. -/
  | rmdir (path : List UInt8)
  /-- `chdir(path)`. -/
  | chdir (path : List UInt8)
  /-- `mkfifo(path, mode)`. -/
  | mkfifo (path : List UInt8) (mode : Int)
  /-- `symlink(target, linkpath)`. -/
  | symlink (target linkpath : List UInt8)
  /-- `linkat(olddirfd, oldpath, newdirfd, newpath, flags)`. -/
  | linkat (olddirfd : Int) (oldpath : List UInt8) (newdirfd : Int) (newpath : List UInt8)
      (flags : Int)
  /-- `fstat64(fd, buf)`, which a source may call as `fstat`. -/
  | fstat (fd : Int)
  /-- `stat64(path, buf)`, which a source may call as `stat`. -/
  | stat (path : List UInt8)
  /-- `lstat64(path, buf)`, which a source may call as `lstat`. -/
  | lstat (path : List UInt8)
  /-- `statx(dirfd, path, flags, mask, buf)`: `path` is null unless `hasPath`, and `buf` is null
  unless `hasBuf`. -/
  | statx (dirfd : Int) (hasPath : Bool) (path : List UInt8) (flags mask : Int) (hasBuf : Bool)
  /-- `opendir(name)`. -/
  | opendir (name : List UInt8)
  /-- `copy_file_range(fd_in, off_in, fd_out, off_out, len, flags)`, each offset the one its
  pointer holds, or none for a null pointer. -/
  | copy_file_range (fd_in : Int) (off_in : Option Int) (fd_out : Int) (off_out : Option Int)
      (len : Nat) (flags : Int)
  /-- `poll(fds, fds.length, timeout)`: each entry's descriptor and the events asked for. -/
  | poll (fds : List (Int × Int)) (timeout : Int)
  /-- `connect(fd, addr, addrlen)`: the bytes of the address, or none for a length the system
  refuses. -/
  | connect (fd : Int) (addr : Option (List UInt8))
  /-- `accept4(fd, addr, addrlen, flags)`, and `accept` with flags 0: `addr` is null unless
  `hasAddr`. -/
  | accept (fd flags : Int) (hasAddr : Bool)
  /-- `shutdown(fd, how)`. -/
  | shutdown (fd how : Int)
  /-- `setsockopt(fd, level, name, optval, optlen)`: the bytes of the value the system reads. -/
  | setsockopt (fd level name : Int) (optlen : Nat) (value : List UInt8)
  /-- `getsockopt(fd, level, name, optval, optlen)`: `optval` is null unless `hasValue`, `optlen`
  is null unless `hasLen`, and `len` is the length `optlen` holds. -/
  | getsockopt (fd level name : Int) (hasValue hasLen : Bool) (len : Nat)
  /-- `getsockname(fd, addr, addrlen)`. -/
  | getsockname (fd : Int)
  /-- `getpeername(fd, addr, addrlen)`. -/
  | getpeername (fd : Int)
  /-- `recv(fd, buf, len, flags)`. -/
  | recv (fd : Int) (len : Nat) (flags : Int)
  /-- `recvfrom(fd, buf, len, flags, src_addr, addrlen)`. -/
  | recvfrom (fd : Int) (len : Nat) (flags : Int)
  /-- `recvmsg(fd, msg, flags)` with a `msghdr` the system accepts: `total` is how many bytes its
  buffers hold together, or `MAX_RW_COUNT = 2147479552` if that is less, `namecap` how many
  bytes of the sender's address its name takes, at most 128, and `controllen` its
  `msg_controllen`. -/
  | recvmsg (fd flags : Int) (total namecap controllen : Nat)
  /-- `recvmsg(fd, msg, flags)` with a `msghdr` the system refuses before it reads a buffer. -/
  | recvmsgRefused (fd flags : Int)
  /-- `send(fd, buf, bytes.length, flags)`. -/
  | send (fd : Int) (bytes : List UInt8) (flags : Int)
  /-- `sendto(fd, buf, bytes.length, flags, dest_addr, addrlen)`: none for a null `dest_addr`,
  the bytes of the address, or none in it for a length the system refuses. -/
  | sendto (fd : Int) (bytes : List UInt8) (flags : Int) (addr : Option (Option (List UInt8)))
  /-- `sendmsg(fd, msg, flags)` with a `msghdr` the system accepts: its name, none without one,
  the first `MAX_RW_COUNT = 2147479552` bytes of its buffers in order, or all of them if they
  are fewer, and the `msg_controllen` bytes of its control
  messages. -/
  | sendmsg (fd flags : Int) (name : Option (List UInt8)) (data control : List UInt8)
  /-- `sendmsg(fd, msg, flags)` with a `msghdr` the system refuses before it reads a buffer. -/
  | sendmsgRefused (fd flags : Int)
  /-- `clock_gettime(clock, tp)`. -/
  | clock_gettime (clock : Int)
  /-- `clock_nanosleep(clock, flags, req, rem)`: a sleep of `secs` seconds and `nanos`
  nanoseconds, or until that time if `flags` has `TIMER_ABSTIME`. -/
  | clock_nanosleep (clock flags secs nanos : Int)
  /-- `waitpid(pid, status, options)`: `status` is null unless `hasStatus`. -/
  | waitpid (pid : Int) (hasStatus : Bool) (options : Int)
  /-- `waitid(idtype, id, infop, options)`: `infop` is null unless `hasInfo`. -/
  | waitid (idtype id : Int) (hasInfo : Bool) (options : Int)
  /-- `getuid()`. -/
  | getuid
  /-- `readlink(path, buf, bufsiz)`: up to `bufsiz` bytes, and at most `isize::MAX`, of the path
  the symbolic link `path` holds. `bufsiz` is the whole `size_t` the call passes. Linux reads it
  as a C `int` and answers `EINVAL` when that is 0 or less, which is when `bufsiz` modulo `2 ^ 32`
  is 0 or at least `2 ^ 31`. The request does not say so: at every `bufsiz` below `2 ^ 64` its
  answer may be any error number from 1 to 4095 or any bytes within that bound, and which of them
  the system gives is for the program's I/O contract to say. At a `bufsiz` of `2 ^ 64` or more,
  which no `size_t` holds, the request is false. -/
  | readlink (path : List UInt8) (bufsiz : Nat)
  /-- `socket(domain, type, protocol)`. -/
  | socket (domain type protocol : Int)
  /-- `socketpair(domain, type, protocol, sv)`. -/
  | socketpair (domain type protocol : Int)
  /-- `pipe2(pipefd, flags)`. -/
  | pipe2 (flags : Int)
  /-- `bind(fd, addr, addrlen)`: the bytes of the address, or none for an `addrlen` over 128,
  which the system answers with an error only. -/
  | bind (fd : Int) (addr : Option (List UInt8))
  /-- `kill(pid, sig)`. -/
  | kill (pid sig : Int)
  /-- `syscall(SYS_pidfd_open, pid, flags)`. -/
  | pidfd_open (pid flags : Int)
  /-- `syscall(SYS_pidfd_send_signal, pidfd, sig, info, flags)` with a null `info`. -/
  | pidfd_send_signal (pidfd sig flags : Int)
  /-- `signal(signum, handler)`, the handler as an integer: 0 is `SIG_DFL` and 1 is `SIG_IGN`. A
  call with any other handler is undefined behaviour in the model, before it makes a request. -/
  | signal (signum handler : Int)

/-- What the system answers a request with. Where the C function reports failure, the answer is
`Except.error` of the error number it leaves in `errno`, and `Except.ok` of what a successful
call returns or writes:

- nothing more than success for a call that returns 0, or 1 for `isatty`;
- the bytes read for `read` and `pread`, the bytes stored for `readlink`, the 144 bytes of the
  `struct stat64` for `fstat`, `stat` and `lstat`, the 256 bytes of the `struct statx` for `statx`,
  and the bytes of the address for `getsockname` and `getpeername`;
- how many bytes were taken for the calls that write or send, and for `copy_file_range`;
- the new descriptor for `open`, `openat`, `dup`, `dup2`, `socket` and `pidfd_open`, the value
  returned for `fcntl`, and the new offset for `lseek`;
- for `pipe2` and `socketpair`, the two descriptors stored; the error of `socketpair` carries the
  error number and, when the system stored two descriptors before it failed, those two;
- for `accept`, the new descriptor and the bytes of the peer's address;
- for `recv`, the count returned and the bytes stored; for `recvfrom`, also the sender's
  address; for `recvmsg`, the count, the bytes, the address, the bytes of the control messages
  and the flags;
- for `getsockopt`, the bytes of the value, whose number goes to `optlen`; its error carries
  the error number and, when the system wrote before it failed, the length and the bytes it
  wrote;
- for `poll`, how many entries are ready and the events on each; its error carries the error
  number and, when the system clears them, the zeroed events;
- for `opendir`, the directory's descriptor and the size of the buffer the library reads it
  with;
- for `waitpid`, the child that changed state and its status, both 0 when none did; for
  `waitid`, the six fields `si_signo`, `si_errno`, `si_code`, `si_pid`, `si_uid` and
  `si_status`, or none without an `infop`;
- for `signal`, the handler before, as an integer; a `signal` that fails returns `SIG_ERR`,
  `2 ^ 64 - 1`.

`clock_gettime` answers with seconds and nanoseconds, `clock_nanosleep` with nothing when the
sleep ends or the time left, if the system reports it, when a signal cuts it short, a `recvmsg`
or `sendmsg` the system refuses with the error number, and `getuid`, which cannot fail, with the
user ID.

What `errno` holds after the call is for the contract of the function that makes it to say.
`kill`, `pidfd_send_signal`, `readlink`, `pipe2`, `socketpair` and `signal` set `errno` to the
error number on failure, as the answer says; the proof rules for these six do not yet track it, so
a contract proved with them gets only that `errno` holds some `int`. -/
abbrev Request.Answer : Request → Type
  | .read .. | .pread .. | .fstat .. | .stat .. | .lstat .. | .statx .. | .getsockname ..
  | .getpeername .. | .readlink .. => Except Int (List UInt8)
  | .write .. | .pwrite .. | .send .. | .sendto .. | .sendmsg .. | .copy_file_range .. =>
    Except Int Nat
  | .«open» .. | .openat .. | .fcntl .. | .dup .. | .dup2 .. | .lseek .. | .socket ..
  | .pidfd_open .. => Except Int Int
  | .close .. | .fsync .. | .fdatasync .. | .ftruncate .. | .flock .. | .ioctl .. | .isatty ..
  | .fchmod .. | .fchown .. | .futimens .. | .utimensat .. | .chmod .. | .chown .. | .lchown ..
  | .rename .. | .unlink .. | .rmdir .. | .chdir .. | .mkfifo .. | .symlink .. | .linkat ..
  | .connect .. | .shutdown .. | .setsockopt .. | .bind .. | .kill .. | .pidfd_send_signal .. =>
    Except Int Unit
  | .poll .. => Except (Int × Option (List Int)) (Int × List Int)
  | .accept .. => Except Int (Int × List UInt8)
  | .getsockopt .. => Except (Int × Option (Int × List UInt8)) (List UInt8)
  | .recv .. => Except Int (Int × List UInt8)
  | .recvfrom .. => Except Int (Int × List UInt8 × List UInt8)
  | .recvmsg .. => Except Int (Int × List UInt8 × List UInt8 × List UInt8 × Int)
  | .opendir .. => Except Int (Int × Int)
  | .waitpid .. => Except Int (Int × Int)
  | .waitid .. => Except Int (List Int)
  | .clock_gettime .. => Int × Int
  | .recvmsgRefused .. | .sendmsgRefused .. => Int
  | .clock_nanosleep .. => Except (Option (Int × Int)) Unit
  | .getuid => UInt32
  | .pipe2 .. => Except Int (Int × Int)
  | .socketpair .. => Except (Int × Option (Int × Int)) (Int × Int)
  | .signal .. => Except Int UInt64

/-- The Rust values, types, calls and memory-access claims that a contract can describe.
`PROP` holds ownership claims; ordinary facts such as type equality have type `Prop`. -/
structure Vocab (PROP : Type) [BI PROP] where
  /-- A pointer without metadata: an address, with the provenance it carries, if any. -/
  Ptr : Type
  /-- A Rust value: an integer, a float, a Boolean, a pointer, a tuple, a variant or a union. -/
  Value : Type
  /-- A description of a type: how its values are stored and which of them are valid. -/
  Ty : Type
  /-- A byte of storage, possibly uninitialised or carrying pointer provenance. -/
  Byte : Type
  /-- The uninitialised byte. -/
  uninitByte : Byte
  /-- An initialised byte without pointer provenance. -/
  initByte : UInt8 → Byte
  /-- An integer value, at any integer type. Whether it fits a type is checked separately by
  `loadable`. -/
  intVal : Int → Value
  /-- A floating-point value given by its exact unsigned bit pattern. This preserves signed
  zeros and NaN payloads. Its width and validity are checked separately by `loadable`. -/
  floatVal : Int → Value
  /-- A `bool` value. -/
  boolVal : Bool → Value
  /-- A pointer without metadata as a value, as a raw pointer, a reference or a `Box` to a sized
  type holds. This constructs a value without asserting validity. -/
  ptrVal : Ptr → Value
  /-- The value `()`: the tuple without fields. -/
  unitVal : Value
  /-- Integer types, with signedness (`true` for signed) and width in bytes. -/
  intTy : Bool → Nat → Ty
  /-- An IEEE binary floating-point type, with width in bytes: 2, 4, 8 or 16. -/
  floatTy : Nat → Ty
  /-- The exact rational value of a finite float, including subnormals. Both signed zeros
  give zero. NaNs, infinities, invalid widths or bit patterns, and non-floats give `none`.
  The value must still satisfy any additional type-validity requirements; check `loadable`.
  This does not treat floating-point operations as rational arithmetic. -/
  floatRat : Ty → Value → Option Rat
  /-- The type `bool`. -/
  boolTy : Ty
  /-- The type of a raw pointer without metadata, `*const T` or `*mut T` at a sized `T`. -/
  rawPtrTy : Ty
  /-- The type `()`. -/
  unitTy : Ty
  /-- `arrayTy τ n`: the array type `[T; n]`, with `τ` the type of its elements. -/
  arrayTy : Ty → Nat → Ty
  /-- The null pointer: address 0, without provenance. -/
  nullPtr : Ptr
  /-- The address of a pointer. -/
  address : Ptr → Int
  /-- Add a byte offset, preserving provenance. This does not assert dereferenceability. -/
  offset : Ptr → Int → Ptr
  /-- `withinAllocation p n`: unless `n` is zero, `p` is derived from an allocation whose address
  range starts at or before `p` and does not end before `p` offset by `n`; for nonnegative `n`,
  the `n` bytes from `p` are within its bounds. This lasting fact about the address range does not
  say that the allocation is still live, and grants no access. -/
  withinAllocation : Ptr → Int → PROP
  /-- `sameAddressAndAllocation p q`: `q` has `p`'s address, and the two are derived from the same
  allocation or neither carries provenance. Their access permissions may differ, as those of a
  reference and of the pointer it was reborrowed from do; the fact does not say that either was
  made from the other. Pointers into one allocation at different addresses do not qualify. -/
  sameAddressAndAllocation : Ptr → Ptr → Prop
  /-- The size and required alignment of a sized type, in bytes, when known. -/
  layout : Ty → Option (Nat × Nat)
  /-- Determine the sized storage of a pointee using the length or vtable metadata carried by
  a pointer value. A slice uses an array of its elements, `str` uses an array of bytes, and a
  trait object uses the storage description for the value described by its vtable. An unsized
  struct tail is handled in the same way. The first argument describes the pointee, not the
  pointer. Metadata of the wrong kind, a vtable pointer the program does not have, a non-pointer
  value, or a result still lacking a size gives `none`. The trait of a vtable is not compared
  with a trait-object pointee: any vtable of the program supplies its storage. A result grants
  no access rights and does not establish pointer validity. -/
  pointeeAt : Ty → Value → Option Ty
  /-- Size and alignment in bytes at the pointer metadata, as queried by `size_of_val` and
  `align_of_val`. This covers sized pointees, slices, `str`, trait objects and unsized struct
  tails. Pointer validity and ownership are separate obligations. -/
  layoutOfVal : Ty → Value → Option (Nat × Nat)
  /-- `vtable vp storage drop`: `vp` identifies a trait-object vtable. `storage` is the type
  describing the size, alignment and bytes of the concrete value behind the trait object.
  `drop` identifies its destructor. It names no Rust type, and equal layouts need not mean equal
  Rust types. `GVocab.vtableFor` and `GVocab.vtableForTrait` are facts of their own that name
  the types; a contract that needs one of them beside this one states both. -/
  vtable : Ptr → Ty → Int → Prop
  /-- `vtableLayout vp size align`: the program has a vtable at the pointer `vp`, and that vtable
  records a size of `size` bytes and an alignment of `align` bytes, the numbers
  `core::intrinsics::vtable_size` and `vtable_align` read at `vp`. It asks for no destructor
  entry, and it names no trait and no Rust type. `vtable` and `GVocab.isVTable` are facts of
  their own; a contract that needs one of them beside this one states both. No law family
  relates it to other fields yet. -/
  vtableLayout : Ptr → Int → Int → Prop
  /-- A sized field's byte offset and type, in declaration order, for a struct,
  tuple or union. Absent fields and other shapes return `none`. Obtaining a field layout
  does not establish that a value satisfies the enclosing type-validity requirements. -/
  field : Ty → Nat → Option (Int × Ty)
  /-- The value can be read or passed at this type: it has the required form, encoding and
  validity. This does not grant permission to access the storage where it is held. -/
  loadable : Value → Ty → Prop
  /-- Exclusive ownership of a cell containing the encoding of this value at this type.
  The value-validity requirements checked by `loadable` are separate. -/
  pointsTo : Ptr → Ty → Value → PROP
  /-- A share of the ownership of a cell containing this encoded value. Share `1` is the whole
  of it, which a write needs; a smaller share is enough to read. A contract states the share it
  takes and gives back. `StorageLaws.typed_split` splits or joins shares, and
  `FullShareLaw.full_share` equates share `1` with `pointsTo`. These laws are explicit premises,
  not consequences of an arbitrary vocabulary. -/
  pointsToF : Ptr → Qp → Ty → Value → PROP
  /-- `unsafeCellAlias τ c p` permits interior-mutable access through `c` to storage of type
  `τ` owned through `p`, as when accessing an `UnsafeCell` through a shared reference. Reading
  or writing still requires the appropriate ownership share through `p`. This grants no lock,
  atomicity or thread-safety guarantee; a wrapper must state its own access rules. For an unsized
  pointee, `τ` describes its storage at the actual length or vtable metadata. Even at size zero,
  `c` needs access permission and must have the same address as `p`. -/
  unsafeCellAlias : Ty → Ptr → Ptr → PROP
  /-- `noArgumentBorrow τ c p`, for storage of type `τ` (read as in `unsafeCellAlias`) of a size
  other than zero: `c` was derived from `p` with no borrow of a function's argument on the way.
  `c` and `p` carry provenance for the same allocation, the borrow `c` carries is the one `p`
  carries or was reborrowed from it, in one step or several, and each borrow after `p`'s down to
  `c`'s own is recorded as never having been the reborrow a function makes, on entry, of a
  reference or `Box` passed to it. Where `c` carries `p`'s own borrow there is none to record.
  It says nothing of the addresses of `c` and `p` and gives no permission to access the
  storage, which is `unsafeCellAlias`: a contract states both. At a `τ` of size zero it says
  only that `τ` has a layout, and a type without a known layout makes the claim false. The
  claim is never used up, but nothing here copies it: a contract that takes it gives it back.
  No law family relates it to other fields yet. -/
  noArgumentBorrow : Ty → Ptr → Ptr → PROP
  /-- Full ownership of a cell of this type's size and alignment, with arbitrary contents,
  including uninitialised bytes. This does not assert that the bytes encode a value. -/
  pointsToAny : Ptr → Ty → PROP
  /-- `pointsToBytes p align q bytes`: a share `q` of the run of stored bytes starting at `p`,
  whose address is a multiple of `align`. The bytes may be uninitialised or carry pointer
  provenance, and need not encode a value. Share `1` gives full ownership, which a write needs;
  smaller shares allow reads. Alignment `1` places no condition on the address.
  `StorageLaws.initialized_bytes` equates initialized bytes at alignment 1 with a typed `u8`
  array at the same share; `StorageLaws.typed_bytes` handles other layouts and encodings. -/
  pointsToBytes : Ptr → Nat → Qp → List Byte → PROP
  /-- The right to deallocate a global-allocator block at its allocation pointer, with this
  size and alignment in bytes. The right at a pointer derived from that pointer is the separate
  claim `globalDealloc`. Its contents are owned separately. At size zero it states no
  allocation right and no pointer-validity or alignment condition. `AllocationLaws.alloc_zero`
  equates that case with `emp`; `AllocationLaws.alloc_dealloc` supplies `globalDealloc`. -/
  globalAlloc : Ptr → Nat → Nat → PROP
  /-- The right to deallocate a global-allocator block through this pointer, including a pointer
  derived from the allocation pointer. Size and alignment are in bytes. The pointer must
  designate the start of the same live block, and outstanding borrows must permit deallocation.
  The contents and the permission to access them are owned separately. At size zero it states
  no allocation right and no pointer-validity or alignment condition, as stated by
  `AllocationLaws.dealloc_zero`. -/
  globalDealloc : Ptr → Nat → Nat → PROP
  /-- Calling this function with these values and parameter types is valid, and establishes
  the stated ownership claims if it returns or unwinds. The arguments must match the complete
  parameter list. The pending panic payloads are unchanged on either outcome; a call that
  raises or catches a panic is stated with `wp_call_unwind`. `CallLaws.preserving_stack`
  relates the ordinary call to unwind-aware calls preserving every incoming payload stack.
  Neither demands termination. -/
  wp_call : Int → List (Value × Ty) → (CallOutcome Value → PROP) → PROP
  /-- A pointer with element-count metadata: the data pointer and count for a slice, byte count
  for `str`, or the metadata of an unsized struct tail of either form. Validity is separate. -/
  slicePtrVal : Ptr → Nat → Value
  /-- A pointer with vtable metadata: the data pointer and vtable pointer of a trait object or
  an unsized struct with a trait-object tail. This constructs a value without asserting validity. -/
  dynPtrVal : Ptr → Ptr → Value
  /-- A struct or tuple value, with its fields in declaration order. -/
  tupleVal : List Value → Value
  /-- An enum value: the variant's Rust discriminant and its fields as one value. -/
  variantVal : Int → Value → Value
  /-- A union value described by its stored byte regions, which may contain uninitialised
  bytes or pointer provenance. These are regions of storage, not Rust fields. Their order
  and lengths follow the union layout; `loadable` checks the required shape. -/
  unionVal : List (List Byte) → Value
  /-- The complete parameter list of the callable with this identity, in call order, including
  compiler-added parameters such as the caller location for `#[track_caller]`. `none` means
  that the callable or its complete parameter types are unavailable. `some []` means that it
  takes no arguments; `some [unitTy]` has one parameter despite its zero-sized storage. Return type and
  calling convention are given separately by `fnRetTy` and `fnConvention`. -/
  fnArgTys : Int → Option (List Ty)
  /-- The type of argument `i` (from 0) of the callable with this identity, or `unitTy` when
  that argument type is unavailable. Use `fnArgTys` to distinguish absence from `()`. -/
  fnArgTy : Int → Nat → Ty
  /-- The return type of the function with this identity, or `unitTy` when unavailable. -/
  fnRetTy : Int → Ty
  /-- The callable with this identity exists and uses this calling convention. A call-site
  contract states this separately from `wp_call` or `wp_call_unwind`; neither fixes an ABI. -/
  fnConvention : Int → CallingConvention → Prop
  /-- The bytes a value of this type is stored as, all initialised and without provenance. -/
  encodes : Ty → Value → List UInt8 → Prop
  /-- Exact stored bytes, including padding, uninitialised bytes and provenance. -/
  encodesRaw : Ty → Value → List Byte → Prop
  /-- These stored bytes describe this value. The value must still satisfy the Rust
  validity requirements checked by `loadable`. -/
  decodesRaw : Ty → List Byte → Value → Prop
  /-- Read-only access to these bytes, at this alignment, in the named global. The bytes
  cannot change while this claim holds. `GlobalLaws` relates this claim to its protocol and
  read-only byte views; together with `ReusableLaws`, it proves that this claim can be reused. -/
  globalBytes : Int → Nat → List UInt8 → PROP
  /-- Read-only access to these stored bytes, at this alignment, in the named global, where a
  byte may be uninitialised or carry pointer provenance, as the bytes of a static that holds a
  reference do. The bytes cannot change while this claim holds. The claim is never used up, but
  nothing here copies it: a contract that takes it gives it back. A contract can state the same
  access with `globalProtocol`, at the access rule that holds some share of these bytes, at
  this alignment, at the global's address (`pointsToBytes`); this field writes it directly. No
  law family relates the two spellings, or this field to other fields, yet. -/
  globalRawBytes : Int → Nat → List Byte → PROP
  /-- Read-only ownership of every program global at its initial contents, the stored bytes
  that `globalInitialBytes` states. It covers writable statics too, so it says that none of
  them ever changes. -/
  globals : PROP
  /-- Read-only access to the initial contents of immutable Rust statics and constant
  allocations, the stored bytes that `globalInitialBytes` states. For every global, writable
  ones included, it also states that its pointer belongs to an allocation made for a global,
  which remains live for the lifetime of the program. The address, size and alignment of that
  allocation are not stated. `GlobalLaws.global_live` obtains `alwaysLive` when a typed share
  at the global address and its layout are also supplied, through an ownership update.
  `ReusableLaws` permits reuse of this claim. It grants no access to the changing contents of
  `static mut` or interior-mutable statics, which a contract states with their own access rules
  (`globalProtocol`). It says nothing of an inline constant without an allocation. -/
  readOnlyGlobals : PROP
  /-- The Rust static or constant allocation with this identity has this actual runtime
  address. This address fact grants no access to the contents and imposes no rule on them. -/
  globalAt : Int → Ptr → Prop
  /-- The named Rust static follows the access rule `R` at its runtime address. The rule
  describes ownership and conditions that must be preserved around access, as with a lock
  protecting shared state. This rule can be reused for changing `static mut` or interior-mutable
  contents; knowing the rule alone does not grant direct access to the protected contents. -/
  globalProtocol : Int → (Ptr → PROP) → PROP
  /-- Every program global has a present, non-null, aligned address that fits the target.
  This address fact names no address, which `globalAt` does for one global, and does not grant
  access to any global contents. -/
  globalsPlaced : Prop
  /-- `globalInitialBytes g align bytes`: the program has a global with this identity and
  alignment, and `bytes` are its initial contents as stored bytes: the bytes the program gives
  it, uninitialised ones included, with the pointers the program stores in it written over the
  bytes at their places. A stored pointer to a global, at any offset including one past the
  end, is that global's runtime pointer (`globalAt`) moved by that offset, its address wrapped
  to 64 bits, and keeps the runtime pointer's provenance. A stored pointer to a function or a
  vtable is the runtime pointer of that function or vtable. A stored pointer whose target has
  no runtime pointer is not written. This is a fact of the program and of those runtime
  pointers: it grants no access to the global and does not say that memory holds these bytes.
  No law family relates it to other fields yet. -/
  globalInitialBytes : Int → Nat → List Byte → Prop
  /-- `upd P`: the access rights at hand can be rearranged into `P` without executing more Rust
  code or changing Rust memory, as a lender's access is restored from the returned ownership
  when a borrow ends. It does not say that `P` already holds. `UpdLaws` introduces and composes
  updates and derives framing. `CallUpdLaw` consumes one before a named call with a matching
  complete signature and valid arguments, or in its postcondition without that guard;
  `InBoundsLaws` consumes one at an in-bounds check. None removes an update from an arbitrary claim. -/
  upd : PROP → PROP
  /-- Reborrowing a valid value of this type, during ordinary evaluation or on function entry,
  preserves the ownership described by `Own` and the additional permissions `R`. The result
  is still valid at this type, but its pointer provenance may differ. A container can require
  this condition separately for each choice of its contents; equality of the earlier and
  later pointer values is not required. `retaggable`, `retaggableBack` and `retaggableWithLoans`
  are distinct conditions. `BorrowingLaws` states the implications between them, including
  preservation from a return capability and the special case of loan-independent ownership. -/
  retaggable : Ty → (Value → PROP) → PROP → Prop
  /-- `retag v ty Q`: reborrowing the value `v` at type `ty` during ordinary evaluation, as a
  function reborrows a reference a call returned to it, not on function entry, has defined
  behaviour, and then `Q` holds of the value it gives, whose pointer provenance may differ from
  that of `v`. This does not perform the reborrow. It is a claim about the reborrow and its
  result condition: it does not establish that `v` or the value the reborrow gives is valid at
  `ty`, and a contract that needs validity states `loadable` separately. `retaggable` is a
  condition on every valid value of a type, and this is a claim about one value at a result
  condition of its own; a contract states the one it needs. No law family relates it to other
  fields yet. -/
  retag : Value → Ty → (Value → PROP) → PROP
  /-- Reborrowing a valid value preserves `R` and ownership `Own x`, where `x` describes its
  contents, and supplies a way to restore access through the earlier pointer value. Once the
  borrower hands back ownership at any final contents `x'`, the earlier pointer regains
  ownership at those same contents through `upd`. This condition can describe shared or mutable
  references, `Box`, and values containing them, including pointers to unsized values.
  A borrow established on function entry cannot be handed back until that call has ended.
  `BorrowingLaws.back_retaggable` derives `retaggable` at each contents index from this condition;
  no converse is supplied. -/
  retaggableBack : ∀ {α : Type}, Ty → (α → Value → PROP) → PROP → Prop
  /-- For a value holding borrows, `Own L x` describes ownership whose hand-back capabilities
  require permissions `L`. Ordinary reborrowing preserves that requirement, the contents `x`
  and the additional permissions `R`. On function entry, handing the borrows back must also wait
  for that call to end. Once it ends, the extra wait can be removed, leaving the requirement `L`.
  A callee that consumes or drops the value states its contract for every possible `L`, so it
  can preserve the capabilities needed to restore access later. This applies to references,
  owning pointers and values containing them. `BorrowingLaws.constant_loans` relates it to
  `retaggable` when ownership does not depend on the loan, and `BorrowingLaws.back_loans`
  constructs it for ownership paired with a return capability. -/
  retaggableWithLoans : ∀ {α : Type}, Ty → (PROP → α → Value → PROP) → PROP → Prop
  /-- A valid call with the pending panic payloads listed from oldest to newest. The supplied
  result condition describes the outcome and the final payload list, including payloads added
  by raising a panic or removed by catching one. A payload pointer alone grants no access to
  its contents. As with `wp_call`, termination is not required. `CallLaws.preserving_stack`
  equates `wp_call` with this form quantified over every incoming stack and requiring that
  stack back unchanged; a call at just one fixed stack is not that equivalence. -/
  wp_call_unwind : Int → List (Value × Ty) → List Ptr →
    (CallOutcome Value → List Ptr → PROP) → PROP
  /-- A sized field's byte offset from the start of the enum and its type, in declaration order,
  for the variant with this Rust discriminant (as `variantVal` takes it) of an enum type.
  Absent variants or fields and other shapes return `none`, as for `field`. -/
  variantField : Ty → Int → Nat → Option (Int × Ty)
  /-- The callable with this identity exists and this pointer is the Rust `fn` pointer to it:
  `ptrVal` of it is the value such a pointer holds, and a call through it calls that callable.
  It says nothing of the behavior of the callable and does not fix which calling convention it
  uses. `SignatureLaws.pointer_convention` supplies some convention; a contract specifies the
  required behavior and convention with `wp_call` and `fnConvention`. -/
  fnPtr : Int → Ptr → Prop
  /-- `keepsDereferenceable P τ v`: wherever the claim `P` holds, the pointee of the pointer value
  `v` of the reference or `Box` type `τ` passes the memory check that evaluating the place `*v`
  makes: unless its size at `v`'s length or vtable metadata is zero, its bytes lie in one live
  allocation. Alignment is not part of it. This grants no access to those bytes and says nothing
  of their contents. A contract takes it as a premise at the `P` it names, a caller-chosen one
  included. `LivenessLaws` supplies constructors from liveness evidence at the actual pointee
  extent and rules for strengthening that evidence. It imposes nothing on a value
  that is not a pointer or whose pointee has no size at its metadata, and never holds at a type
  that is not a reference or `Box`. -/
  keepsDereferenceable : PROP → Ty → Value → Prop
  /-- The calling thread's `errno` holds this `c_int`. A call that may set `errno` takes this
  claim and gives it back at the value it leaves there, as a C library function that fails does;
  a contract that never changes `errno` need not mention it. The claim grants no access to the
  memory where `errno` is stored. -/
  errno : Int → PROP
  /-- The calling thread's `errno` is stored at this pointer, the one `__errno_location` returns
  on that thread. This address fact grants no access to it. -/
  errnoAt : Ptr → Prop
  /-- An atomic write through this pointer does not write a read-only global. If the pointer
  carries provenance, the address of every program global does too, and each global in the
  pointer's allocation is a writable static. A pointer without provenance always qualifies. This
  grants no access and does not assert that the pointer is valid or aligned. -/
  atomicWritable : Ptr → Prop
  /-- `atomicUpdate A B Φ` lends one atomic operation the memory it works on. When the operation
  runs it receives `A x`, for some `x`, and gives back `B x` in the same step; its holder then
  has `Φ x`. No other thread runs in between, so `A x` may be memory that other threads share.
  The model runs every atomic operation as one indivisible step, whatever its memory ordering,
  so this holds at a `Relaxed` operation as at a `SeqCst` one. That is a limit of the model:
  the claim says nothing of what a weaker ordering allows on hardware. An update serves one
  operation and grants nothing else. -/
  atomicUpdate : ∀ {α : Type}, (α → PROP) → (α → PROP) → (α → PROP) → PROP
  /-- `apartFromLibraryBlocks R p`: `R` is evidence that `p` points into none of the blocks the C
  library keeps for itself and lets the program only read. An atomic write through `p` checks
  this first, and the check leaves `R` as it was. A contract takes this as a premise at the `R`
  it names; `AtomicPreconditionLaws.whole_apart` supplies evidence from full ownership of a
  positive-sized typed cell, and that family also transports existing evidence between pointers.
  It takes `R` beside the update,
  so the memory the update lends cannot also be `R`. -/
  apartFromLibraryBlocks : PROP → Ptr → Prop
  /-- `inBounds p n P`: offsetting `p` by `n` bytes passes the in-bounds check of `ptr::offset`
  and `add`, and then `P` holds. Unless `n` is zero, `p` must be derived from a live allocation
  holding every byte between `p` and `p` offset by `n`. The result must lie in the address space.
  The check changes no memory; `P` is what the contract keeps once it has passed. -/
  inBounds : Ptr → Int → PROP → PROP
  /-- `request r k`: what the caller owes for the system to carry out the operation `r`: `k` of
  every answer the system may give. For input and output the program's I/O contract records, the
  caller must also hold the record of earlier operations, the contract must allow some answer
  after it, and `k` of each answer it allows gets the record extended by this operation and that
  answer. It is meant for arguments in the range of their C types, and never holds for a length
  `recv` or `recvfrom` could not take as a `size_t`. This does not make the request. -/
  request : (r : Request) → (r.Answer → PROP) → PROP
  /-- The right to give back with `free` a live block of the C library's heap, as `malloc`,
  `calloc`, `realloc` and `posix_memalign` give out, that starts at this pointer, with this
  size in bytes and the alignment in bytes it was allocated at, an integer that nothing here
  says is positive. The pointer is the one the library returned or is derived from it by
  reborrows that still permit freeing the block. The contents and the permission to access them
  are owned separately. Unlike `globalAlloc`, it is a right to a live block at size zero too. -/
  cHeapBlock : Ptr → Nat → Int → PROP
  /-- `vouchesLive R p align n`: `R`, kept, shows that `p` is non-null, in the address space and
  aligned to `align` bytes, and, unless `n` is zero, that the `n` bytes at `p` lie in a live
  allocation that `p`'s provenance reaches with its access permissions in place. It grants no
  access to the bytes, and `R` need not own them, so an atomic update can own the value while
  `R` stays with the caller. A contract takes this as a premise at the `R` it names: which
  claims vouch can also be established using `LivenessLaws`, which covers byte shares,
  zero-byte extents and `alwaysLive` at a known layout. -/
  vouchesLive : PROP → Ptr → Nat → Nat → Prop
  /-- `liveShare p dq ty`: a share `dq` of the liveness of the allocation that holds the storage
  of a value of type `ty` at `p`. While the share is held that allocation is not freed. `dq` is
  an owned fraction (`.own q`), the discarded share (`.discard`) or both (`.ownDiscard q`). The
  discarded share is never used up, and `ReusableLaws` permits its reuse. With it the storage
  stays allocated for the rest of the program: `alwaysLive p ty` is the claim at that share, by
  definition. `p` carries provenance, is non-null and aligned for `ty`, and the borrow permission
  `p` carries is recorded for its allocation. `p` is at or after the start of that allocation
  and, unless `ty` has size zero, the size of `ty` fits in it from `p`. A type without a known
  layout makes the claim false. It grants no access to the contents, which are owned separately.
  No law family relates the other shares to other fields yet. -/
  liveShare : Ptr → DFrac → Ty → PROP
  /-- `allocationAlwaysLive p`: `p` carries provenance, and the allocation that provenance names
  stays allocated for the rest of the program, as a static's does. It says nothing of `p`'s
  address, alignment or borrow permission, or of where the allocation starts and ends, which
  `alwaysLive` states for a value's storage. The claim is never used up, but nothing here copies
  it: a contract that takes it gives it back. It grants no access to memory. No law family
  relates it to other fields yet. -/
  allocationAlwaysLive : Ptr → PROP
  /-- `refLayout refTy τ`: `refTy` is a reference type, `&T` or `&mut T`, where `T` has the same
  layout rule as `τ`: the same size and alignment when sized, and the same layout at each length
  or vtable when unsized. It identifies no Rust type and grants no access rights. -/
  refLayout : Ty → Ty → Prop
  /-- `refCells refTy w n`: `refTy` is a shared reference type `&T`, and reborrowing a reference
  of that type with the length or vtable metadata of the pointer value `w` (its address does not
  matter) covers `n` bytes, every one of them inside an `UnsafeCell`, as for `&Cell<T>`. The
  reborrow then makes none of them read-only. Any other type or a non-pointer value gives no such
  fact. This grants no access rights and does not establish pointer validity. -/
  refCells : Ty → Value → Nat → Prop
  /-- `cellRange refTy w off n`: `refTy` is a shared reference type `&T`, `w` is a pointer value,
  `off` is not negative, and the `n` bytes from offset `off` of the pointee of a reference of
  that type with the length or vtable metadata of `w` (its address does not matter) are all bytes
  of the pointee inside an `UnsafeCell`, as the `Cell<usize>` field of a struct is. A reborrow as
  `&T` then makes none of them read-only. With `n = 0` it names no byte: it says only that
  `refTy` is such a type, that `w` is a pointer value at whose metadata the `UnsafeCell` bytes
  of `T` can be described, as a slice's can with a length, and that `off` is not negative. It
  does not say that a pointee with that metadata has a size, or that `off` lies within it: at
  `&[u8]` it holds at every length, a negative one included, and at every offset that is not
  negative. At a sized `T` it does not depend on `w`. Any other type, a non-pointer value, a
  negative offset or a byte past the pointee's end gives no such fact. This grants no access
  rights and does not establish pointer validity. -/
  cellRange : Ty → Value → Int → Nat → Prop
  /-- `invariant N P`: `P` holds at all times and is shared by every thread, under the name `N`.
  Code may use what `P` holds for at most one indivisible step at a time, such as one atomic
  operation, and must restore `P` by the end of that step. The caller chooses `N` freely:
  whatever the name, an atomic operation can work on memory that `P` holds (`atomicUpdate`). It
  says nothing of a step that uses two invariants. `ReusableLaws` permits reuse of the invariant;
  it does not open the protected claim. No public law here creates or opens an arbitrary invariant. -/
  invariant : Namespace → PROP → PROP
  /-- `readOnlyBytes p align bytes`: the run of stored bytes `bytes` starting at `p`, whose
  address is a multiple of `align`, stays readable by every thread for the rest of the program,
  as the text of a static message does. Where the run is not empty, whole ownership of a
  non-empty run starting at `p` cannot stand beside it, so nothing writes or frees the bytes
  through such ownership. An empty run names no byte: the claim then excludes nothing, and
  whole ownership of the storage at `p` can stand beside it. It does not say which allocation
  holds the bytes. `ReusableLaws` permits reuse; no law here extracts a `pointsToBytes` share.
  `GlobalLaws` constructs this claim from an invariant of a byte share or from global bytes. -/
  readOnlyBytes : Ptr → Nat → List Byte → PROP
  /-- The right to join or detach the thread with this ID, the `pthread_t` its creator
  received, once, together with the record that the thread was created. Detaching the thread
  gives it up, and so does a join of it by another thread.
  `ThreadResourceLaws.join_exclusive` says that two of them for one thread are never held
  together. -/
  threadJoinable : Int → PROP
  /-- `threadKey key q dtor`: the share `q` of the live `pthread_key_t` `key`, as
  `pthread_key_create` made it with the destructor `dtor` (`none` for none). Any share shows that
  the key is live and lets the running thread set its value for it. Share 1 is the whole key,
  which `pthread_key_delete` takes. Shares of one key add up to at most 1 and agree on the
  destructor, so each thread or module that uses the key holds its own. This grants no access to
  any thread's value for the key. -/
  threadKey : Int → Qp → Option Ptr → PROP
  /-- `threadKeyValues vals`: the running thread's value for every `pthread` key, `vals key`,
  null where it has none. `pthread_getspecific` reads it, and `pthread_setspecific`, with a share
  of a key, changes it at that key. It is held once per thread, says nothing about which keys are
  live, and grants nothing on another thread's values. -/
  threadKeyValues : (Int → Ptr) → PROP
  /-- The running thread's copy of the thread-local static with this identity is at this
  pointer. This address fact grants no access to its contents. -/
  threadLocalAt : Int → Ptr → Prop
  /-- The destructors the running thread has registered for its exit, as with
  `__cxa_thread_atexit_impl`: each a destructor's function pointer and its argument, the most
  recent last, owned whole. The thread calls them at exit, the most recent first. -/
  threadDtors : List (Ptr × Ptr) → PROP
  /-- `dtorsCallable I`: whenever `I` holds of a list of destructors with a most recent entry,
  that entry's function pointer is a C function taking the argument as a raw pointer and
  returning `()`, whose call with the rest of the list registered is valid, does not unwind, and
  returns with some list registered and `I` of it. `ReusableLaws` permits reuse;
  `ThreadResourceLaws` constructs the protocol from suitable destructor call contracts. -/
  dtorsCallable : (List (Ptr × Ptr) → PROP) → PROP
  /-- A valid call that exposes a pointer's provenance, as `p as usize` does, and tells its
  caller that the pointer was `p`: the caller can then direct a later integer-to-pointer cast to
  `p` (`wp_call_with_exposed`). A function that does not report the pointer it exposed to its
  caller has no such contract. The call names the pointer and nothing more: it grants no access
  to memory, and the exposure itself is `exposed p`, which a contract's result condition gives.
  As with `wp_call`, the arguments must match the complete parameter list and termination is not
  required. -/
  wp_call_exposing : Int → List (Value × Ty) → Ptr → (CallOutcome Value → PROP) → PROP
  /-- A valid call whose integer-to-pointer cast the caller directs to `p`. The cast takes `p`'s
  provenance, which must have been exposed: the call does not state that it has, so a contract
  asks for `exposed p`. Directed to a `p` without provenance, the cast may return any
  provenance, as one that no caller directs does. A function whose cast takes no direction from
  its caller has no such contract. The call grants no access to memory. As with `wp_call`, the
  arguments must match the complete parameter list and termination is not required. -/
  wp_call_with_exposed : Int → List (Value × Ty) → Ptr → (CallOutcome Value → PROP) → PROP
  /-- `p` carries provenance: the allocation and borrow permission through which it may access
  memory, rather than being a bare address such as `nullPtr`. A pure fact about the pointer value;
  it grants no access. -/
  hasProvenance : Ptr → Prop
  /-- `p`'s provenance, if it has one, has been exposed, as exposing it (`p as usize`) records for
  good: an integer-to-pointer cast that its caller directs to `p` (`wp_call_with_exposed`) needs
  this to take `p`'s provenance. It grants no access to memory. -/
  exposed : Ptr → PROP
  /-- `nonGlobal p`: `p` carries provenance, and the allocation it names is not a global one. It
  is not the allocation of a static, unless the static is thread-local, nor that of a constant.
  It is none of the blocks the C library keeps for itself and lets the program only read, and
  none of those made for the environment or for the program's arguments. Nor is it one of the
  writable static records that `getpwuid` and `getpwnam` return. A thread's copy of a
  thread-local static and the allocations of functions and vtables count as non-global, as a
  local's allocation and a heap block do. It does not say that the allocation is still live,
  and it grants no access. The claim is never used up, but nothing here copies it: a contract
  that takes it gives it back. No law family relates it to other fields yet. -/
  nonGlobal : Ptr → PROP
  /-- `basicUpd P`: the claims at hand can be rearranged into `P` by themselves, without
  executing Rust code. The rearrangement itself reads and changes no memory and takes nothing
  from an invariant, whatever `P` says. It needs nothing of memory's bookkeeping, which `upd P`
  reads, so it can run at the instant of an atomic operation, while an invariant lends what it
  keeps to that operation. It does not say that `P` already holds. Nothing here makes
  `basicUpd P` from `P`, joins two such updates or carries another claim into one, so a
  contract that gives `basicUpd P` serves one that takes `basicUpd P`. No law family relates it
  to other fields yet. -/
  basicUpd : PROP → PROP
  /-- `invariantUpd P`: the claims at hand can be rearranged into `P` without executing Rust
  code, possibly by briefly opening invariants among them, each of which holds again
  afterwards. It works at the full mask only: it starts at a moment at which every invariant is
  closed, and not inside the one step for which an invariant is open. It does not say that `P`
  already holds. `upd P` reads memory's bookkeeping, as when a borrow ends, and `invariantUpd P`
  may open invariants. Nothing here makes `invariantUpd P` from `P`, joins two such updates,
  carries another claim into one or opens an invariant, so a contract that gives
  `invariantUpd P` serves one that takes `invariantUpd P`. No law family relates it to `upd` or
  to other fields yet. -/
  invariantUpd : PROP → PROP
  /-- `environment q E`: the share `q` of the process's environment variables, held at the
  `NAME` and `VALUE` pairs `E` in order. Any share shows that the variables are `E`, and
  `getenv` reads with one. A program starts with share 1, the whole of what it holds, and a call
  that changes the variables, as `setenv` does, takes that whole. It grants no access to memory,
  the strings `environ` points to included. No law family relates it to other fields yet. -/
  environment : Qp → List (List UInt8 × List UInt8) → PROP
  /-- `libcVersionAnswered s`: `s` is a version string the C library may report when
  `gnu_get_libc_version` asks for its version. A pure fact about the system the program runs on:
  it does not say that `gnu_get_libc_version` has been called, that `s` is the only string the
  library may report, or that `s` has no NUL byte and is valid UTF-8. No law family relates it
  to other fields yet. -/
  libcVersionAnswered : List UInt8 → Prop
  /-- `fileSystemKernel`: the record of the operations made so far that the program's I/O
  contract records, on a system whose I/O contract is that of a model of the operating system's
  kernel that keeps a file system, run from some start state with some model of the rest of the
  kernel. The record is one that model may produce, and in every state the model may be in after
  it the file system is the same. The claim names neither that file system nor the start state,
  and says nothing of the descriptor table. A program has one record of those operations, and
  this claim holds it; a `request` for an operation the I/O contract records asks its caller for
  it, and `fileDescriptor` and `openableFile` hold it too. So this claim cannot be held in
  separating conjunction with another `fileSystemKernel`, with `fileDescriptor`, with
  `openableFile` or with such a `request`: no caller has the record twice. It grants no access
  to memory. No law family relates it to other fields yet. -/
  fileSystemKernel : PROP
  /-- `fileDescriptor fd bytes off`: the record of the operations made so far that the program's
  I/O contract records and of the descriptors open after them, on a system whose I/O contract is
  that of a model of the operating system's kernel that keeps a file system, run from some start
  state with some model of the rest of the kernel. The record is one that model may produce, and
  in every state the model may be in after it the file system is the same and `fd` refers to a
  file description private to the program, open for reading, of a regular file that holds
  `bytes`, with its offset at `off`. The description's status flags do not have `O_DIRECT`
  there: with that flag Linux may refuse a read whose buffer, offset or length is not aligned to
  the logical block size, and that model's read of a file does not look at the flag. The claim
  names neither the file system nor the file. A program has one record of those operations, and
  this claim holds it; `fileSystemKernel` and `openableFile` hold it too, and a `request` for an
  operation the I/O contract records asks its caller for it. So this claim cannot be held in
  separating conjunction with another `fileDescriptor`, with `fileSystemKernel`, with
  `openableFile` or with such a `request`: no caller has the record twice. That limits what is
  held at once, not what is done in turn: a contract that gives the record back leaves it for
  the next one. It grants no access to memory. No law family relates it to other fields yet. -/
  fileDescriptor : Int → List UInt8 → Int → PROP
  /-- `openableFile path flags bytes`: the record of the operations made so far that the program's
  I/O contract records and of the descriptors open after them, on a system whose I/O contract is
  that of a model of the operating system's kernel that keeps a file system, run from some start
  state with some model of the rest of the kernel that answers every reservation of a descriptor
  with success: no call fails there because the process is at its limit on open descriptors
  (`EMFILE`). The record is one that model may produce, and in every state the model may be in after
  it the file system is the same, as many file descriptions have been made and the lowest descriptor
  number not in use is a C `int` that is not negative. The access mode of `flags` is `O_RDONLY`,
  `flags` have none of `O_CREAT`, `O_TRUNC`, `O_NONBLOCK`, `O_DIRECT` and `O_NOATIME`, and that file
  system answers an `open` of the path `path`, given without its NUL, with `flags` and mode 0 by
  opening a regular file that holds `bytes` once it is open. With write access or one of those five
  flags Linux may refuse an `open` that the model answers with a descriptor, as it refuses one with
  `O_NOATIME` of a file the process does not own (`EPERM`); `O_DIRECT` is also a flag
  `fileDescriptor` takes no file description with. Under that I/O contract every answer to the
  `open` is a descriptor. So a contract that takes this claim assumes that the `open` does not fail
  with `EMFILE`, at the system-wide limit on open files (`ENFILE`) or for want of memory (`ENOMEM`),
  that no signal interrupts it (`EINTR`), and that the path has no symbolic link that Linux's
  `fs.protected_symlinks` refuses to follow (`EACCES`), a link that model follows. The claim names
  neither the file system nor the file, and does not say that a descriptor is open on the file. A
  program has one record of those operations, and this claim holds it; `fileSystemKernel` and
  `fileDescriptor` hold it too, and a `request` for an operation the I/O contract records asks its
  caller for it. So this claim cannot be held in separating conjunction with another `openableFile`,
  with `fileSystemKernel`, with `fileDescriptor` or with such a `request`: no caller has the record
  twice. A run gets this claim at its start only, and nothing turns `fileDescriptor` back into it,
  so a program gets `fileDescriptor` from it for one descriptor at most. It grants no access to
  memory. No law family relates it to other fields yet. -/
  openableFile : List UInt8 → Int → List UInt8 → PROP
  /-- The names of ghost variables (`ghostVar`). A contract quantifies over names; no field
  gives a particular one. -/
  GhostName : Type
  /-- `ghostVar γ dq n`: the ghost variable named `γ` holds the integer `n`. A ghost variable is
  an integer that exists only in the proof: it is kept beside the program's memory, not in it,
  and the claim grants no access to memory. Contracts use one to track the state of a protocol,
  such as the panic count a static holds or whether a static that is written once has been
  set. A `basicUpd` gives a new variable at any value, whole (`.own 1`), and changes the value
  of a variable held whole; a share less than 1 does not change it. `dq` is a share, as for
  `liveShare`: an owned fraction (`.own q`), the discarded share (`.discard`) or both
  (`.ownDiscard q`), and the discarded share is never used up. Shares of one name add up to at
  most 1, and all claims about one name agree on `n`. Share 1 is the whole variable: no other
  claim about `γ` stands beside it. The claim at `.own (q + r)` is the claims at `.own q` and
  `.own r` together. While a `.discard` claim holds the value cannot change, and a share that
  stands beside it is less than 1; a `basicUpd` gives the `.discard` claim from any claim
  about `γ`, at the same value. `.ownDiscard q` states both, the share `q` and the `.discard`
  claim. No law family states these relations or relates it to other fields yet: a contract
  that divides a variable or changes its value states the claims it takes and the claims it
  gives, and one that takes a `.discard` claim gives it back. -/
  ghostVar : GhostName → DFrac → Int → PROP
  /-- `deallocDerived r p`: `p` is `r`, or was reborrowed from `r` in one step or several, and
  no reborrow on the way is one that a function made of a reference passed to it in a call that
  is still running. The reborrow a function makes of a `Box` passed to it may lie on the way,
  during its call too. `p` has `r`'s address, and where `r` carries no provenance `p` is `r`.
  The claim gives no permission to access memory and no allocation right: a contract states
  those beside it. It is never used up, but nothing here copies it: a contract that takes it
  gives it back. No law family relates it to other fields yet. -/
  deallocDerived : Ptr → Ptr → PROP
  /-- The ID of the running thread: the thread that makes a contract's calls, whose `errno`,
  `threadKeyValues` and `threadDtors` this vocabulary describes. It is an ID as `threadJoinable`
  takes one. A contract of `pthread_join` that waits for another thread to end asks with it that
  the thread it joins is not the running one. No law family relates it to other fields yet. -/
  runningThread : Int
  /-- `threadKeysNext n`: `n` is the `pthread_key_t` that the process's next `pthread_key_create`
  makes in the model. The numbering is the model's, which follows Miri: the main thread starts
  with this claim at 1, a call that finds `n` fitting a `u32` takes the claim and gives it back
  at `n + 1`, beside the whole new key with the destructor the call was given,
  `threadKey n 1 dtor`, and a key's deletion does not move it, so no number is used twice. glibc
  may give another number, 0 among them, and its call fails with `EAGAIN` once
  `PTHREAD_KEYS_MAX` keys exist, 1,024 on x86-64 Linux: a contract stated with this claim
  describes the model's call, not glibc's. It is the process's claim, the same on every thread,
  and two claims agree on `n`. No law family states that or relates it to other fields yet. -/
  threadKeysNext : Int → PROP

/-- The size component of the layout at a pointer value, in bytes. -/
abbrev Vocab.sizeOfVal {PROP : Type} [BI PROP] (S : Vocab PROP) (ty : S.Ty) (v : S.Value) :
    Option Nat := (S.layoutOfVal ty v).map Prod.fst

/-- The alignment component of the layout at a pointer value, in bytes. -/
abbrev Vocab.alignOfVal {PROP : Type} [BI PROP] (S : Vocab PROP) (ty : S.Ty) (v : S.Value) :
    Option Nat := (S.layoutOfVal ty v).map Prod.snd

/-- A named call: `wp_call` at the function's identity. -/
abbrev Vocab.call {PROP : Type} [BI PROP] (S : Vocab PROP) (f : RustFn)
    (args : List (S.Value × S.Ty)) (Q : CallOutcome S.Value → PROP) : PROP :=
  S.wp_call f.id args Q

/-- A named call that observes the panic payload stack on either outcome. -/
abbrev Vocab.callUnwind {PROP : Type} [BI PROP] (S : Vocab PROP) (f : RustFn)
    (args : List (S.Value × S.Ty)) (before : List S.Ptr)
    (Q : CallOutcome S.Value → List S.Ptr → PROP) : PROP :=
  S.wp_call_unwind f.id args before Q

/-- A named call that exposes `p`'s provenance and tells its caller that the pointer was `p`. -/
abbrev Vocab.callExposing {PROP : Type} [BI PROP] (S : Vocab PROP) (f : RustFn)
    (args : List (S.Value × S.Ty)) (p : S.Ptr) (Q : CallOutcome S.Value → PROP) : PROP :=
  S.wp_call_exposing f.id args p Q

/-- A named call whose integer-to-pointer cast the caller directs to `p`. -/
abbrev Vocab.callWithExposed {PROP : Type} [BI PROP] (S : Vocab PROP) (f : RustFn)
    (args : List (S.Value × S.Ty)) (p : S.Ptr) (Q : CallOutcome S.Value → PROP) : PROP :=
  S.wp_call_with_exposed f.id args p Q

/-- The complete parameter list of a named function, including compiler-added parameters.
An unavailable signature gives `none`; a function taking no arguments gives `some []`. -/
abbrev Vocab.argTys {PROP : Type} [BI PROP] (S : Vocab PROP) (f : RustFn) :
    Option (List S.Ty) :=
  S.fnArgTys f.id

/-- The type of argument `i` (from 0) of a named function, or `unitTy` when unavailable.
Use `argTys` when the number of arguments matters. -/
abbrev Vocab.argTy {PROP : Type} [BI PROP] (S : Vocab PROP) (f : RustFn) (i : Nat) : S.Ty :=
  S.fnArgTy f.id i

/-- The return type of a named function, or `unitTy` when unavailable. -/
abbrev Vocab.retTy {PROP : Type} [BI PROP] (S : Vocab PROP) (f : RustFn) : S.Ty :=
  S.fnRetTy f.id

/-- A named global holds these bytes at this alignment, and always will. -/
abbrev Vocab.global {PROP : Type} [BI PROP] (S : Vocab PROP) (g : RustGlobal) (align : Nat)
    (bytes : List UInt8) : PROP :=
  S.globalBytes g.id align bytes

/-- Require the call to return normally with a value satisfying `Q` if it finishes;
unwinding is excluded. This does not require the call to finish. -/
def Vocab.returns {PROP : Type} [BI PROP] (S : Vocab PROP) (Q : S.Value → PROP) :
    CallOutcome S.Value → PROP
  | .returned v => Q v
  | .unwound => iprop(False)

/-- Ownership shares for consecutive cells, with the distance between them given in bytes
by `stride`. Relating that distance to the type layout is a separate condition. An empty list
owns no cells and places no condition on the pointer. -/
def Vocab.array {PROP : Type} [BI PROP] (S : Vocab PROP) (p : S.Ptr)
    (ty : S.Ty) (stride : Nat) (q : Qp) : List S.Value → PROP
  | [] => iprop(emp)
  | v :: vs => iprop(S.pointsToF p q ty v ∗ S.array (S.offset p stride) ty stride q vs)

/-- `offsetFrom l r P`: the in-bounds checks of `offset_from` between `l` and `r` pass, and then
`P` holds: `l` can move to `r`'s address and `r` to `l`'s, each within the allocation it is derived
from. Between two pointers at the same address both offsets are zero and the checks ask for no
allocation. `PointerLaws.offsetFrom_same` supplies the claim from `P` when that address fits the
target, and `InBoundsLaws` supplies consequence and update rules for the checks. -/
abbrev Vocab.offsetFrom {PROP : Type} [BI PROP] (S : Vocab PROP) (l r : S.Ptr) (P : PROP) : PROP :=
  S.inBounds l (S.address r - S.address l) (S.inBounds r (S.address l - S.address r) P)

/-- `alwaysLive p ty`: the storage of a value of type `ty` at `p` stays allocated for the rest of
the program: `liveShare p .discard ty`, the discarded share of its allocation's liveness. `p`
carries provenance, is non-null and aligned for `ty`, and the borrow permission `p` carries is
recorded for its allocation. `p` is at or after the start of that allocation and, unless `ty` has
size zero, the size of `ty` fits in it from `p`. A type without a known layout makes the claim
false. `ReusableLaws` permits reuse, and `LivenessLaws` derives a vouch at a known layout with
positive alignment. It grants no access to the contents, which are owned separately, for example
under a static's access rule. -/
def Vocab.alwaysLive {PROP : Type} [BI PROP] (S : Vocab PROP) (p : S.Ptr) (ty : S.Ty) : PROP :=
  S.liveShare p .discard ty

/-- Whole ownership of a block of the C library's heap, as `malloc`, `calloc`, `realloc` and
`posix_memalign` give out, starting at this pointer and holding exactly these stored bytes: the
right to give it back with `free` (`cHeapBlock`, at the number of the bytes and the alignment
the block was allocated at) together with the bytes themselves, owned whole (`pointsToBytes`).
The pointer is the one the library returned or is derived from it by reborrows that still permit
freeing the block. -/
def Vocab.cHeap {PROP : Type} [BI PROP] (S : Vocab PROP) (p : S.Ptr) (bytes : List S.Byte) :
    PROP :=
  iprop(∃ align : Int, S.cHeapBlock p bytes.length align ∗ S.pointsToBytes p 1 1 bytes)

/-- What the C library's `free` takes: nothing for a null pointer, and otherwise a block of the C
library's heap at this pointer, owned whole with any bytes. -/
def Vocab.cFreeable {PROP : Type} [BI PROP] (S : Vocab PROP) (p : S.Ptr) : PROP :=
  iprop(<affine> ⌜S.address p = 0⌝ ∨ ∃ bytes : List S.Byte, S.cHeap p bytes)

/-- The metadata a pointer value carries beside its pointer: `thin` for none, as a pointer to a
sized value has; `elements n` for an element count, as a pointer to a slice, a `str` or an unsized
struct with such a tail has; `vtable vp` for a vtable pointer, as a pointer to a trait object or
to an unsized struct with such a tail has. The laws' `pointerValue` takes the same three cases
as `none`, `some (.inl n)` and `some (.inr vp)` of an `Option (Nat ⊕ P)`; the type is declared
here because this module stands below the laws. -/
inductive PtrMeta (P : Type) where
  | thin
  | elements (n : Nat)
  | vtable (vp : P)

/-- `withMeta m p`: the pointer `p` as a value with the metadata `m`: `ptrVal p`,
`slicePtrVal p n` or `dynPtrVal p vp`. This constructs a value without asserting validity. It is
the laws' `pointerValue` at the same pointer, with `m` read as that function's optional element
count or vtable pointer. No law family mentions `withMeta` itself: `LivenessLaws` and
`CellRangeLaws` speak of the same values through `pointerValue`. -/
def Vocab.withMeta {PROP : Type} [BI PROP] (S : Vocab PROP) : PtrMeta S.Ptr → S.Ptr → S.Value
  | .thin, p => S.ptrVal p
  | .elements n, p => S.slicePtrVal p n
  | .vtable vp, p => S.dynPtrVal p vp

/-- `pointeeOwn τ m p q w`: the share `q` of the value `w` behind the pointer `p` with the
metadata `m`, at the pointee type `τ`, sized or not: `pointsToF p q τ' w` at the sized storage
`τ'` that `pointeeAt` gives for `τ` at `withMeta m p`. Where `pointeeAt` gives none the claim is
false. `τ` describes the pointee, not the pointer. No law family mentions it yet: `PointeeLaws`
and `StorageLaws` speak of the `pointeeAt` and `pointsToF` it unfolds to. -/
def Vocab.pointeeOwn {PROP : Type} [BI PROP] (S : Vocab PROP) (τ : S.Ty) (m : PtrMeta S.Ptr)
    (p : S.Ptr) (q : Qp) (w : S.Value) : PROP :=
  iprop(∃ τ' : S.Ty, (<affine> ⌜S.pointeeAt τ (S.withMeta m p) = some τ'⌝) ∗
    S.pointsToF p q τ' w)

/-- `bytesBack τ m r p q`: the way back from the pointer `p` to the pointer `r` it was reborrowed
from, for the stored bytes of a pointee of type `τ` at the metadata `m`. Whoever holds the share
`q` of stored bytes at `p`, of the size of the storage `pointeeAt` gives for `τ` at
`withMeta m r`, can turn it by `upd` into the same share of the same bytes at `r`. It is a
capability and is used up; it asks for no alignment of either pointer. Between a pointer and
itself `UpdLaws.upd_intro` gives it. No law family composes two of them yet. -/
def Vocab.bytesBack {PROP : Type} [BI PROP] (S : Vocab PROP) (τ : S.Ty) (m : PtrMeta S.Ptr)
    (r p : S.Ptr) (q : Qp) : PROP :=
  iprop(∀ (τ' : S.Ty) (size align : Nat) (bs : List S.Byte),
    (<affine> ⌜S.pointeeAt τ (S.withMeta m r) = some τ' ∧ S.layout τ' = some (size, align) ∧
      bs.length = size⌝) -∗
    S.pointsToBytes p 1 q bs -∗ S.upd (S.pointsToBytes r 1 q bs))

/-- `mutOwn τ m L x w`: what a mutable reference `w` to a pointee of type `τ` at the metadata `m`
owns after any number of reborrows, with `x.1` the pointer it was first lent from and `x.2` the
value behind it, and `L` the permissions its hand-back needs. `w` is `withMeta m p` at a pointer
`p` with the address of `x.1`, and it owns the value whole (`pointeeOwn τ m p 1 x.2`). Given `L`,
as often as it is given, `p` is `x.1` or was reborrowed from it with no reborrow on the way that
a still running call made of a reference passed to it (`deallocDerived x.1 p`). Given `L` once
more, the bytes at `p` go back to `x.1` (`bytesBack τ m x.1 p 1`), and that is used up. A
reference that was never reborrowed is the case `p = x.1`. `retagMut` states
`retaggableWithLoans` at this ownership family. No law family mentions it yet. -/
def Vocab.mutOwn {PROP : Type} [BI PROP] (S : Vocab PROP) (τ : S.Ty) (m : PtrMeta S.Ptr)
    (L : PROP) (x : S.Ptr × S.Value) (w : S.Value) : PROP :=
  iprop(∃ p : S.Ptr, (<affine> ⌜w = S.withMeta m p ∧ S.address p = S.address x.1⌝) ∗
    S.pointeeOwn τ m p 1 x.2 ∗ □ (L -∗ S.deallocDerived x.1 p) ∗
    (L -∗ S.bytesBack τ m x.1 p 1))

/-- `retagMut τ refTy m R`: mutable references of the type `refTy` to pointees of type `τ` at the
metadata `m` can be reborrowed, during ordinary evaluation and on function entry, given the
permissions `R`, which each reborrow gives back. Two conditions, both stated here. Where such a
pointee is owned whole behind a pointer, that pointer with the metadata `m` is a valid value of
`refTy` (`loadable`). And `retaggableWithLoans refTy (mutOwn τ m) R`: a reborrow gives a
reference at the same address that owns the same value, is derived from the lender's pointer as
`deallocDerived` says, and has the way back of the bytes to it; after a reborrow on function
entry the last two wait for that call to end. A contract of a function that takes `&mut T`
states it as a premise at the type of that parameter. `BorrowingLaws.loans_frame` adds an
unrelated permission to `R`; no law family supplies the condition at a type yet. -/
def Vocab.retagMut {PROP : Type} [BI PROP] (S : Vocab PROP) (τ refTy : S.Ty)
    (m : PtrMeta S.Ptr) (R : PROP) : Prop :=
  (∀ (p : S.Ptr) (v : S.Value), S.pointeeOwn τ m p 1 v ⊢
    iprop((<affine> ⌜S.loadable (S.withMeta m p) refTy⌝) ∗ S.pointeeOwn τ m p 1 v)) ∧
  S.retaggableWithLoans refTy (S.mutOwn τ m) R

/-- A Rust contract stated using only the public values, types and ownership claims. -/
abbrev Property := ∀ {PROP : Type} [BI PROP], Vocab PROP → Prop

end Rust2Lean.Public
