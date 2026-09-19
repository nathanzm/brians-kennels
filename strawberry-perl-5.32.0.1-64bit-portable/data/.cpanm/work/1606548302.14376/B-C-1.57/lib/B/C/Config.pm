# written by B::C Makefile.PL. $extra_{cflags,libs} need a leading space if used.
package B::C::Config;

$VERSION = '1.57';
# -fav-init optimization
$have_independent_comalloc = 0;
$use_declare_independent_comalloc = 0;

# broken or patched upstream 5.22 ByteLoader. undef for yet undecided
$have_byteloader = 0;
# since cperl 5.22.2:
$have_op_rettype = 0;
$have_HEK_STATIC = 0;
# use extra compiler flags, after ccopts, resp. ldopts
$extra_cflags = "";
$extra_libs = "";
@deps = qw( AnyDBM_File AutoLoader B B::AV B::Asmdata B::BINOP B::BM B::C B::C::Config B::C::InitSection B::C::Section B::CC B::COP B::CV B::FAKEOP B::FM B::GV B::HE B::HV B::INVLIST B::IO B::IV B::LEXWARN B::LISTOP B::LOGOP B::LOOP B::MAGIC B::METHOP B::NULL B::NV B::OBJECT B::OP B::PADLIST B::PADNAME B::PADNAMELIST B::PADOP B::PMOP B::PV B::PVIV B::PVLV B::PVMG B::PVNV B::PVOP B::REGEXP B::RHE B::RV B::SPECIAL B::STASHGV B::SV B::SVOP B::UNOP B::UNOP_AUX B::UV CORE CORE::GLOBAL CPAN CPAN::Config Carp Config DB DynaLoader EV Encode Errno Exporter Exporter::Heavy ExtUtils ExtUtils::Constant ExtUtils::Constant::ProxySubs Fcntl File File::HomeDir FileHandle IO IO::File IO::Handle IO::Poll IO::Seekable IO::Socket IO::Socket::SSL Internals Net Net::DNS O POSIX PerlIO PerlIO::Layer PerlIO::scalar Portable Portable::CPAN Portable::Config Portable::FileSpec Portable::HomeDir Portable::LoadYaml Portable::minicpan Regexp SelectSaver Symbol Tie Tie::Hash Tie::Hash::NamedCapture UNIVERSAL Win32 Win32CORE XSLoader __ANON__ constant main mro overload overload::numbers overloading re strict threads utf8 version warnings Socket );

our %Config = (
  'archlib' => 'C:\\Users\\natha\\Desktop\\strawberry-perl-5.32.0.1-64bit-portable\\perl\\lib',
  'archname' => 'MSWin32-x64-multi-thread',
  'byteorder' => '12345678',
  'cc' => 'gcc',
  'ccflags' => ' -DWIN32 -DWIN64 -D__USE_MINGW_ANSI_STDIO -DPERL_TEXTMODE_SCRIPTS -DPERL_IMPLICIT_CONTEXT -DPERL_IMPLICIT_SYS -DUSE_PERLIO -fwrapv -fno-strict-aliasing -mms-bitfields',
  'd_c99_variadic_macros' => undef,
  'd_dlopen' => 'define',
  'd_isinf' => 'define',
  'd_isnan' => 'define',
  'd_longdbl' => 'define',
  'dlext' => 'xs.dll',
  'i_dlfcn' => 'define',
  'ivdformat' => '"I64d"',
  'ivsize' => '8',
  'ld' => 'g++.exe',
  'ldflags' => '-s -L"C:\\Users\\natha\\Desktop\\strawberry-perl-5.32.0.1-64bit-portable\\perl\\lib\\CORE" -L"C:\\Users\\natha\\Desktop\\strawberry-perl-5.32.0.1-64bit-portable\\c\\lib"',
  'libs' => ' -lmoldname -lkernel32 -luser32 -lgdi32 -lwinspool -lcomdlg32 -ladvapi32 -lshell32 -lole32 -loleaut32 -lnetapi32 -luuid -lws2_32 -lmpr -lwinmm -lversion -lodbc32 -lodbccp32 -lcomctl32',
  'longsize' => '4',
  'mad' => undef,
  'nvgformat' => '"g"',
  'osname' => 'MSWin32',
  'osvers' => '10.0.19041.388',
  'perlpath' => 'C:\\Users\\natha\\Desktop\\strawberry-perl-5.32.0.1-64bit-portable\\perl\\bin\\perl.exe',
  'privlib' => 'C:\\Users\\natha\\Desktop\\strawberry-perl-5.32.0.1-64bit-portable\\perl\\lib',
  'ptrsize' => '8',
  'sitearch' => 'C:\\Users\\natha\\Desktop\\strawberry-perl-5.32.0.1-64bit-portable\\perl\\site\\lib',
  'sitelib' => 'C:\\Users\\natha\\Desktop\\strawberry-perl-5.32.0.1-64bit-portable\\perl\\site\\lib',
  'sizesize' => '8',
  'static_ext' => 'Win32CORE',
  'usecperl' => undef,
  'usedl' => 'define',
  'useithreads' => 'define',
  'uselongdouble' => undef,
  'usemultiplicity' => 'define',
  'usemymalloc' => 'n',
  'uvuformat' => '"I64u"',
  'version' => '5.32.0'
);

1;
