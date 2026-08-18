
module RCL
    module librcl
        using CBinding
        let
            c`-fparse-all-comments
                -I../miniros2/prefix/include/rcl
                -I../miniros2/prefix/include/rcutils
                -I../miniros2/prefix/include/rmw
                -I../miniros2/prefix/include/rcl_yaml_param_parser
                -I../miniros2/prefix/include/type_description_interfaces
                -I../miniros2/prefix/include/rosidl_runtime_c
                -I../miniros2/prefix/include/service_msgs
                -I../miniros2/prefix/include/builtin_interfaces
                -I../miniros2/prefix/include/rosidl_typesupport_interface
                -I../miniros2/prefix/include/rosidl_dynamic_typesupport
                -L../miniros2/prefix/lib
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
