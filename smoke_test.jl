# Minimal end-to-end smoke test: create an rcl publisher and subscription
# (in the same process) on the compiled-in RMW implementation, publish a
# builtin_interfaces/msg/Time message, and confirm it is received via
# rcl_wait + rcl_take.
#
# Julia translation of ../miniros2/smoke_test/rcl_pubsub_smoke_test.c

include("main.jl")
using CBinding
using .RCL.librcl

const RCL_RET_OK = Cint(0)
const RCL_RET_TIMEOUT = Cint(2)

# CBinding's field/array access sugar (`ptr.field[]`, pointer arithmetic, ...)
# only works on its own Cptr type, not on a plain Base.Ref. `cref` gives both:
# a GC-tracked Ref that owns the memory (stack-like — reclaimed once nothing
# references it, no manual free needed) and a Cptr view over it to pass to C
# and to use for field access. Callers must keep the returned Ref alive
# (typically via GC.@preserve) for as long as the Cptr is in use.
function cref(v::T) where T
    r = Ref(v)
    p = Cptr{T}(Base.unsafe_convert(Ptr{T}, r))
    return r, p
end

function check_rcl(ret, what)
    if ret != RCL_RET_OK
        err = c"RCL.librcl.rcutils_get_error_string"[]()
        msg = unsafe_string(pointer(Ref(err)))
        c"RCL.librcl.rcutils_reset_error"[]()
        error("FAIL: $what -> $msg (ret=$ret)")
    end
    return ret
end

function main()
    init_options_r, init_options = cref(c"RCL.librcl.rcl_get_zero_initialized_init_options"[]())
    context_r, context = cref(c"RCL.librcl.rcl_get_zero_initialized_context"[]())
    node_r, node = cref(c"RCL.librcl.rcl_get_zero_initialized_node"[]())
    node_options_r, node_options = cref(c"RCL.librcl.rcl_node_get_default_options"[]())
    pub_options_r, pub_options = cref(c"RCL.librcl.rcl_publisher_get_default_options"[]())
    publisher_r, publisher = cref(c"RCL.librcl.rcl_get_zero_initialized_publisher"[]())
    sub_options_r, sub_options = cref(c"RCL.librcl.rcl_subscription_get_default_options"[]())
    subscription_r, subscription = cref(c"RCL.librcl.rcl_get_zero_initialized_subscription"[]())
    msg_out_r, msg_out = cref(c"RCL.librcl.builtin_interfaces__msg__Time"())
    msg_in_r, msg_in = cref(c"RCL.librcl.builtin_interfaces__msg__Time"())

    GC.@preserve init_options_r context_r node_r node_options_r pub_options_r publisher_r sub_options_r subscription_r msg_out_r msg_in_r begin
        check_rcl(c"RCL.librcl.rcl_init_options_init"[](init_options, c"RCL.librcl.rcl_get_default_allocator"[]()), "rcl_init_options_init")

        argv = c"char const * const *"(C_NULL)
        check_rcl(c"RCL.librcl.rcl_init"[](Cint(0), argv, init_options, context), "rcl_init")

        check_rcl(
            c"RCL.librcl.rcl_node_init"[](node, "smoke_test_node", "", context, node_options),
            "rcl_node_init",
        )

        ts = c"RCL.librcl.rosidl_typesupport_c__get_message_type_support_handle__builtin_interfaces__msg__Time"[]()

        check_rcl(
            c"RCL.librcl.rcl_publisher_init"[](publisher, node, ts, "/smoke_test_chatter", pub_options),
            "rcl_publisher_init",
        )

        check_rcl(
            c"RCL.librcl.rcl_subscription_init"[](subscription, node, ts, "/smoke_test_chatter", sub_options),
            "rcl_subscription_init",
        )

        # Give discovery a moment (needed for some RMW implementations even in-process).
        count = Ref{Csize_t}(0)
        for _ in 1:50
            if c"RCL.librcl.rcl_publisher_get_subscription_count"[](publisher, count) != RCL_RET_OK
                c"RCL.librcl.rcutils_reset_error"[]()
            end
            count[] > 0 && break
            sleep(0.1)
        end

        c"RCL.librcl.builtin_interfaces__msg__Time__init"[](msg_out)
        msg_out.sec[] = Int32(42)
        msg_out.nanosec[] = UInt32(12345)

        received = false
        c"RCL.librcl.builtin_interfaces__msg__Time__init"[](msg_in)

        for _ in 1:20
            received && break
            check_rcl(c"RCL.librcl.rcl_publish"[](publisher, msg_out, C_NULL), "rcl_publish")

            wait_set_r, wait_set = cref(c"RCL.librcl.rcl_get_zero_initialized_wait_set"[]())
            GC.@preserve wait_set_r begin
                check_rcl(
                    c"RCL.librcl.rcl_wait_set_init"[](wait_set, 1, 0, 0, 0, 0, 0, context, c"RCL.librcl.rcl_get_default_allocator"[]()),
                    "rcl_wait_set_init",
                )
                check_rcl(c"RCL.librcl.rcl_wait_set_clear"[](wait_set), "rcl_wait_set_clear")
                index = Ref{Csize_t}(0)
                check_rcl(c"RCL.librcl.rcl_wait_set_add_subscription"[](wait_set, subscription, index), "rcl_wait_set_add_subscription")

                ret = c"RCL.librcl.rcl_wait"[](wait_set, Clonglong(500_000_000)) # RCL_MS_TO_NS(500)
                if ret == RCL_RET_OK && (wait_set.subscriptions + index[])[] != C_NULL
                    take_ret = c"RCL.librcl.rcl_take"[](subscription, msg_in, C_NULL, C_NULL)
                    if take_ret == RCL_RET_OK
                        received = true
                    else
                        c"RCL.librcl.rcutils_reset_error"[]()
                    end
                elseif ret == RCL_RET_TIMEOUT
                    c"RCL.librcl.rcutils_reset_error"[]()
                else
                    println(stderr, "rcl_wait failed (ret=$ret)")
                    c"RCL.librcl.rcutils_reset_error"[]()
                end
                check_rcl(c"RCL.librcl.rcl_wait_set_fini"[](wait_set), "rcl_wait_set_fini")
            end
        end

        status = 0
        if !received
            println(stderr, "FAIL: never received published message")
            status = 1
        elseif msg_in.sec[] != msg_out.sec[] || msg_in.nanosec[] != msg_out.nanosec[]
            println(stderr, "FAIL: received message mismatch (sec=$(msg_in.sec[]) nanosec=$(msg_in.nanosec[]))")
            status = 1
        else
            rmw_impl = get(ENV, "RMW_IMPLEMENTATION", "(default)")
            println("PASS: received Time{sec=$(msg_in.sec[]), nanosec=$(msg_in.nanosec[])} via RMW_IMPLEMENTATION=$rmw_impl")
        end

        c"RCL.librcl.builtin_interfaces__msg__Time__fini"[](msg_out)
        c"RCL.librcl.builtin_interfaces__msg__Time__fini"[](msg_in)

        status |= c"RCL.librcl.rcl_subscription_fini"[](subscription, node) != RCL_RET_OK
        status |= c"RCL.librcl.rcl_publisher_fini"[](publisher, node) != RCL_RET_OK
        status |= c"RCL.librcl.rcl_node_fini"[](node) != RCL_RET_OK
        status |= c"RCL.librcl.rcl_shutdown"[](context) != RCL_RET_OK
        status |= c"RCL.librcl.rcl_context_fini"[](context) != RCL_RET_OK
        status |= c"RCL.librcl.rcl_init_options_fini"[](init_options) != RCL_RET_OK

        exit(status)
    end
end

main()
