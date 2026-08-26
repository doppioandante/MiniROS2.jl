
module RCL
    module librcl
        using CBinding
        using Libdl

        # librmw_implementation.so runs an eager "is $RMW_IMPLEMENTATION
        # loadable" self-check as a load-time (constructor) side effect, and
        # that check calls libc exit(1) directly — not a catchable Julia
        # error — if it can't dlopen the backend yet. `using miniros2jazzy_jll`
        # below dlopens librmw_implementation as one of its declared library
        # products, so if RMW_IMPLEMENTATION is already set when that
        # `using` runs, the whole process is killed before we ever get a
        # chance to preload the backend ourselves. Unset it around the
        # `using` and restore it after, once the JLL (and the backend we
        # preload right after) are safely loaded.
        _saved_rmw_impl = get(ENV, "RMW_IMPLEMENTATION", nothing)
        delete!(ENV, "RMW_IMPLEMENTATION")
        using miniros2jazzy_jll
        _saved_rmw_impl !== nothing && (ENV["RMW_IMPLEMENTATION"] = _saved_rmw_impl)

        let
            prefix = miniros2jazzy_jll.artifact_dir
            # librmw_implementation dlopen()s the concrete RMW backend
            # (e.g. librmw_cyclonedds_cpp.so) by bare name at runtime — that's
            # not a DT_NEEDED entry our -rpath below covers, and it's not
            # fixed by setting LD_LIBRARY_PATH either: glibc's dynamic linker
            # only parses that variable once at process startup, not on each
            # later dlopen() call. Instead, pre-load the plugin by absolute
            # path now (with RTLD_GLOBAL) so it's already resident in the
            # process by the time librmw_implementation dlopen()s it by bare
            # SONAME — dlopen finds an already-loaded library by name
            # regardless of search path. Its own deps (libddsc etc.) resolve
            # fine via its baked-in $ORIGIN rpath from the BinaryBuilder build.
            Libdl.dlopen(joinpath(prefix, "lib", "librmw_cyclonedds_cpp.so"), Libdl.RTLD_GLOBAL | Libdl.RTLD_NOW)
            c`-fparse-all-comments
                -I$(prefix)/include/rcl
                -I$(prefix)/include/rcutils
                -I$(prefix)/include/rmw
                -I$(prefix)/include/rcl_yaml_param_parser
                -I$(prefix)/include/type_description_interfaces
                -I$(prefix)/include/rosidl_runtime_c
                -I$(prefix)/include/service_msgs
                -I$(prefix)/include/builtin_interfaces
                -I$(prefix)/include/rosidl_typesupport_interface
                -I$(prefix)/include/rosidl_dynamic_typesupport
                -L$(prefix)/lib
                -Wl,-rpath,$(prefix)/lib
                -lrcl
                -lrcutils
                -lrmw
                -lbuiltin_interfaces__rosidl_generator_c
                -lbuiltin_interfaces__rosidl_typesupport_c
            `
        end
        # 'c' (libc) lets declarations from arbitrarily-nested system headers
        # (stdint.h internals, etc.) get bound; 'i' (implic) lets nested
        # same-tree headers (e.g. rcl/rcl.h -> rcl/node.h) get bound too.
        # Without both, CBinding only wraps symbols from the headers listed
        # directly below and silently skips everything they #include.
        c"""
            #include <stddef.h>
            #include <stdint.h>
            #include <stdbool.h>
            #include <stdarg.h>
            #include <stdio.h>
            #include <time.h>
            #include <rcutils/allocator.h>
            #include <rcutils/error_handling.h>
            #include <rmw/rmw.h>
            #include <rosidl_runtime_c/message_type_support_struct.h>
            #include <builtin_interfaces/msg/time.h>
            #include <rcl/rcl.h>
        """ciq
    end

    using CBinding
    using .librcl
end
