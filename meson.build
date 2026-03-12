project('clang-build',
        'cpp',
        default_options : {
          'cpp_std' : 'c++20',
          'wrap_mode' : 'forcefallback',
        },
        meson_version : '>=1.2.0',
)

sources = [
  'main.cpp'
]

executable(
  'clang-build',
  sources,
  cpp_args : ['-Wimplicit-fallthrough'],
  install : true,
)
