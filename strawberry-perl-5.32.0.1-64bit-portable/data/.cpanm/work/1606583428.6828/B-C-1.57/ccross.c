/* created at Sat Nov 28 12:11:09 2020 with B::C 1.57 for /usr/bin/perl for cross target armv4l-linux */
#define PERL_CORE
#include "EXTERN.h"
#include "perl.h"
#include "XSUB.h"

/* Workaround for mapstart: the only op which needs a different ppaddr */
#undef Perl_pp_mapstart
#define Perl_pp_mapstart Perl_pp_grepstart
#undef OP_MAPSTART
#define OP_MAPSTART OP_GREPSTART

#ifdef BROKEN_STATIC_REDECL
#define Static extern
#else
#define Static static
#endif /* BROKEN_STATIC_REDECL */

#ifdef BROKEN_UNION_INIT
#error BROKEN_UNION_INIT no longer needed, as Perl requires an ANSI compiler
#endif

/* No longer available when C<PERL_CORE> is defined. */
#ifndef Nullsv
#  define Null(type) ((type)NULL)
#  define Nullsv Null(SV*)
#  define Nullhv Null(HV*)
#  define Nullgv Null(GV*)
#  define Nullop Null(OP*)
#endif
#ifndef GV_NOTQUAL
#  define GV_NOTQUAL 0
#endif
/* Since 5.8.8 */
#ifndef Newx
#  define Newx(v,n,t)    New(0,v,n,t)
#endif
/* Since 5.14 */
#if !defined(PERL_STATIC_INLINE)
#  ifdef HAS_STATIC_INLINE
#    define PERL_STATIC_INLINE static inline
#  else
#    define PERL_STATIC_INLINE static
#  endif
#endif
/* cperl compat */
#ifndef HEK_STATIC
# define HEK_STATIC(hek) 0
#endif

#if defined(PERL_GLOBAL_STRUCT_PRIVATE)
 static struct perl_vars* my_plvarsp;
 struct perl_vars* Perl_GetVarsPrivate(void) { return my_plvarsp; }
#endif


#define XS_DynaLoader_boot_DynaLoader boot_DynaLoader
EXTERN_C void boot_DynaLoader (pTHX_ CV* cv);

static void xs_init (pTHX);
static void dl_init (pTHX);
#define XS_DynaLoader_boot_DynaLoader boot_DynaLoader
EXTERN_C void boot_DynaLoader (pTHX_ CV* cv);

static void xs_init (pTHX);
static void dl_init (pTHX);

EXTERN_C void destruct_main( PerlInterpreter *my_perl );


#define UNUSED 0
#define sym_0 0

static void
my_mg_RC_off(pTHX_ SV* sv, int type) {
  MAGIC *mg;
  for (mg = SvMAGIC(sv); mg; mg = mg->mg_moremagic) {
    if (mg->mg_type == type && (mg->mg_flags | MGf_REFCOUNTED))
      mg->mg_flags &= ~MGf_REFCOUNTED;
  }
}

PERL_STATIC_INLINE HEK *
my_share_hek( pTHX_ const char *str, I32 len );
#undef share_hek
#define share_hek(str, len) my_share_hek( aTHX_ str, len );

PERL_STATIC_INLINE HEK *
my_share_hek_0( pTHX_ const char *str, I32 len);

#define HEK_HE(hek)							\
    ((struct shared_he *)(((char *)(hek))				\
			      - STRUCT_OFFSET(struct shared_he,		\
					      shared_he_hek)))
#define HEK_shared_he(hek)						\
    ((struct shared_he *)(((char *)(hek))				\
			      - STRUCT_OFFSET(struct shared_he,		\
					      shared_he_hek)))		\
	->shared_he_he

#define hek_hek_refcount(hek)						\
    HEK_shared_he(hek).he_valu.hent_refcount

#define unshare_hek_hek(hek)   --(hek_hek_refcount(hek))

/* unfortunately we have to override this perl5.22 struct.
   The Padname string buffer in xpadn_str is pointed by xpadn_pv.
    */
#define _PADNAME_BASE \
    char *	xpadn_pv;		\
    HV *	xpadn_ourstash;		\
    union {				\
	HV *	xpadn_typestash;	\
	CV *	xpadn_protocv;		\
    } xpadn_type_u;			\
    U32		xpadn_low;		\
    U32		xpadn_high;		\
    U32		xpadn_refcnt;		\
    int		xpadn_gen;		\
    U8		xpadn_len;		\
    U8		xpadn_flags

#ifdef PERL_PADNAME_MINIMAL
#define MY_PADNAME_BASE _PADNAME_BASE
#else
#define MY_PADNAME_BASE struct padname	xpadn_padname
#endif

struct my_padname_with_str_8 {
    MY_PADNAME_BASE;
    char	xpadn_str[8];
};
typedef struct my_padname_with_str_8 PADNAME_8;
typedef struct p5rx RE;
Static IV PL_sv_objcount = 0; /* deprecated with 5.21.1 but still needed and used */
SV* sv;
Static GV *gv_list[13];
Static COP cop_list[1];
Static OP op_list[1];
Static UNOP unop_list[1];
Static LISTOP listop_list[1];
Static SVOP svop_list[1];
Static XPV xpv_list[2];
Static XPVAV xpvav_list[3];
Static XPVHV xpvhv_list[1];
Static PADNAMELIST padnamelist_list[1];
Static XPVMG xpvmg_list[10];
Static XPVIO xpvio_list[1];
Static SV sv_list[18];
Static PADNAME_8 padname_8_list[2];
dJMPENV;
Static const char emptystring[] = "\0";
Static const char xsfile[] = "universal.c";
#define ptr_undef 0
#ifndef get_svs
#  define get_svs(str, flags) get_sv((str), (flags))
#  define get_avs(str, flags) get_av((str), (flags))
#  define get_hvs(str, flags) get_hv((str), (flags))
#endif
Static HV *hv0;
Static const char pv0[] = "main";
Static HEK *hek0;
Static HV *hv1;
Static HEK *hek1;
Static const char pv1[] = "IO::File";
Static HEK *hek2;
Static HEK *hek3;
Static HEK *hek4;
Static const char pv2[] = "C:/Users/natha/Desktop/strawberry-perl-5.32.0.1-64bit-portable/perl/lib/Carp.pm";

Static COP cop_list[1] = {
	{ (OP*)&svop_list[0], (OP*)&unop_list[0], NULL,  0, 195, 0, 0, 0, 1, 0, 1, 0, 0x1, 0x0, 1, 63, NULL, 256, 8487, pWARN_STD, NULL }, /* cop_list[0]  */
};

Static OP op_list[1] = {
	{ (OP*)&cop_list[0], (OP*)&cop_list[0], NULL,  0, 198, 0, 0, 0, 1, 0, 1, 0, 0x1, 0x0 }, /* op_list[0]  */
};

Static UNOP unop_list[1] = {
	{ (OP*)&listop_list[0], (OP*)&listop_list[0], NULL,  0, 342, 0, 0, 0, 1, 0, 0, 0, 0x6, 0x1, (OP*)&svop_list[0] }, /* unop_list[0]  */
};

Static LISTOP listop_list[1] = {
	{ 0, 0, NULL,  1, 199, 0, 0, 0, 1, 0, 0, 0, 0xd, 0x40, &op_list[0], (OP*)&unop_list[0] }, /* listop_list[0]  */
};

Static SVOP svop_list[1] = {
	{ (OP*)&unop_list[0], (OP*)&unop_list[0], NULL,  1, 5, 0, 0, 0, 1, 0, 0, 0, 0x2, 0x40, Nullsv }, /* svop_list[0]  */
};

Static XPV xpv_list[2] = {
	{ Nullhv, {0}, 7, 0 }, /* xpv_list[0]  */
	{ Nullhv, {0}, 79, 0 }, /* xpv_list[1]  */
};

Static XPVAV xpvav_list[3] = {
	{ Nullhv, {0}, -1, -1, 0 }, /* xpvav_list[0]  */
	{ Nullhv, {0}, -1, -1, 0 }, /* xpvav_list[1]  */
	{ Nullhv, {0}, -1, -1, 0 }, /* xpvav_list[2]  */
};

Static XPVHV xpvhv_list[1] = {
	{ Nullhv, {0}, 63, 0 }, /* xpvhv_list[0]  */
};

Static PADNAMELIST padnamelist_list[1] = {
	{ 1, NULL, 1, 0, 2 /* +1 */ }, /* padnamelist_list[0]  */
};

Static XPVMG xpvmg_list[10] = {
	{ Nullhv, {0}, 10, 12, {0}, {0.00} }, /* xpvmg_list[0]  */
	{ Nullhv, {0}, 12, 14, {0}, {0.00} }, /* xpvmg_list[1]  */
	{ Nullhv, {0}, 8, 10, {0}, {0.00} }, /* xpvmg_list[2]  */
	{ Nullhv, {0}, 8, 10, {0}, {0.00} }, /* xpvmg_list[3]  */
	{ Nullhv, {0}, 8, 10, {0}, {0.00} }, /* xpvmg_list[4]  */
	{ Nullhv, {0}, 1, 2, {3}, {0.00} }, /* xpvmg_list[5]  */
	{ Nullhv, {0}, 32, 33, {0}, {0.00} }, /* xpvmg_list[6]  */
	{ Nullhv, {0}, 45, 46, {0}, {0.00} }, /* xpvmg_list[7]  */
	{ Nullhv, {0}, 34, 36, {0}, {0.00} }, /* xpvmg_list[8]  */
	{ Nullhv, {0}, 21, 23, {0}, {0.00} }, /* xpvmg_list[9]  */
};

Static XPVIO xpvio_list[1] = {
	{ Nullhv,{0},0,0,{0},0,{0},0,60,0,NULL,Nullgv,NULL,Nullgv,NULL,Nullgv,'>',0x0 }, /* xpvio_list[0]  */
};

Static SV sv_list[18] = {
	{ NULL, 18, SVTYPEMASK|0x01000000, {0} }, /* sv_list[0]  */
	{ &xpvio_list[0], 2, 0x10000f, {0} }, /* sv_list[1]  */
	{ &xpvav_list[0], 5, 0x40c0000b, {0} }, /* sv_list[2]  */
	{ &xpvmg_list[0], 1, 0x10404407, {0} }, /* sv_list[3]  */
	{ &xpvmg_list[1], 1, 0x10404407, {0} }, /* sv_list[4]  */
	{ &xpvmg_list[2], 1, 0x10404407, {0} }, /* sv_list[5]  */
	{ &xpvmg_list[3], 1, 0x10604407, {0} }, /* sv_list[6]  */
	{ &xpvmg_list[4], 1, 0x10604407, {0} }, /* sv_list[7]  */
	{ &xpvmg_list[5], 1, 0x604407, {0} }, /* sv_list[8]  */
	{ &xpvav_list[1], 1, 0x4000000b, {0} }, /* sv_list[9]  */
	{ &xpv_list[0], 1, 0x18014403, {0} }, /* sv_list[10]  */
	{ &xpvhv_list[0], 1, 0x2200000c, {0} }, /* sv_list[11]  */
	{ &xpv_list[1], 1, 0x4403, {(char*)pv2} }, /* sv_list[12]  */
	{ &xpvav_list[2], 2, 0x4000000b, {0} }, /* sv_list[13]  */
	{ &xpvmg_list[6], 1, 0x4407, {0} }, /* sv_list[14]  */
	{ &xpvmg_list[7], 1, 0x4407, {0} }, /* sv_list[15]  */
	{ &xpvmg_list[8], 1, 0x10004407, {0} }, /* sv_list[16]  */
	{ &xpvmg_list[9], 1, 0x10004407, {0} }, /* sv_list[17]  */
};

Static PADNAME_8 padname_8_list[2] = {
	{ NULL, (HV*)Nullsv, {(HV*)Nullsv}, 0, 0, 0xfffffd3e, 0, 0, 0x0, 0 }, /* padname_8_list[0]  */
	{ ((char*)&padname_8_list[1])+STRUCT_OFFSET(struct my_padname_with_str_8, xpadn_str[0]), (HV*)Nullsv, {(HV*)Nullsv}, 0, 0, 0xffffffcf, 0, 0, 0x0, "" }, /* padname_8_list[1]  */
};

/* The first assignment got already refcount bumped */
PERL_STATIC_INLINE HEK *
my_share_hek( pTHX_ const char *str, I32 len) {
    U32 hash;
    dVAR;
    PERL_HASH(hash, str, abs(len));
    return share_hek_hek(Perl_share_hek(aTHX_ str, len, hash));
}

PERL_STATIC_INLINE HEK *
my_share_hek_0( pTHX_ const char *str, I32 len) {
    U32 hash;
    dVAR;
    PERL_HASH(hash, str, abs(len));
    return Perl_share_hek(aTHX_ str, len, hash);
}

static void perl_init0(pTHX) /* fixup_ppaddr */
{
	};

static void perl_init_aaaa(pTHX)
{
	dVAR;
	listop_list[0].op_ppaddr = PL_ppaddr[OP_LEAVE];
	op_list[0].op_ppaddr = PL_ppaddr[OP_ENTER];
	unop_list[0].op_ppaddr = PL_ppaddr[OP_REQUIRE];
	svop_list[0].op_ppaddr = PL_ppaddr[OP_CONST];
	cop_list[0].op_ppaddr = PL_ppaddr[OP_NEXTSTATE];
	hv0 = gv_stashpvn(pv0, 4, GV_ADD); /* main */
	CopSTASH_set(&cop_list[0], hv0);
	CopFILE_set(&cop_list[0], "t/cross.pl");
	
	/* done main optree, extra subs which might be unused */
	gv_list[0] = gv_fetchpv("stdout", GV_NOTQUAL, SVt_PVGV);
	SvREFCNT(gv_list[0]) = 2;
	gv_list[1] = gv_fetchpv("stdin", GV_NOTQUAL, SVt_PVGV);
	SvREFCNT(gv_list[1]) = 2;
	gv_list[2] = gv_fetchpv("stderr", GV_NOTQUAL, SVt_PVGV);
	SvREFCNT(gv_list[2]) = 2;
	SvFLAGS(PL_defgv) = 0x48009;
	GvFLAGS(PL_defgv) = 0x12; 
	GvLINE(PL_defgv) = 160;
	SvREFCNT(PL_defgv) = 655;
	GvREFCNT(PL_defgv) += 1;
	gv_list[4] = gv_fetchpvn_flags("STDOUT", 6, GV_NOTQUAL|GV_ADD, SVt_PV);
	SvFLAGS(gv_list[4]) = 0x48009;
	GvFLAGS(gv_list[4]) = 0x2; 
	GvLINE(gv_list[4]) = 0;
	SvREFCNT(gv_list[4]) = 25;
	GvREFCNT(gv_list[4]) += 1;
	hek0 = share_hek("t/cross.pl", 10);
	GvFILE_HEK(gv_list[4]) = hek0;
	IoIFP((IO*)&sv_list[1]) = IoOFP((IO*)&sv_list[1]) = PerlIO_stdout();
	gv_list[5] = gv_fetchpvn_flags("IO::File::ISA", 13, GV_ADD, SVt_PV);
	SvFLAGS(gv_list[5]) = 0x8009;
	GvFLAGS(gv_list[5]) = 0x2; 
	GvLINE(gv_list[5]) = 0;
	GvAV(gv_list[5]) = (AV*)&sv_list[2];
	gv_list[6] = gv_fetchpvn_flags("IO::File::AUTOLOAD", 18, GV_ADD, SVt_PV);
	SvFLAGS(gv_list[6]) = 0x8009;
	GvFLAGS(gv_list[6]) = 0x2; 
	GvLINE(gv_list[6]) = 91;
	SvREFCNT(gv_list[6]) = 2;
	hek1 = share_hek("C:/Users/natha/Desktop/strawberry-perl-5.32.0.1-64bit-portable/perl/vendor/lib/Portable/LoadYaml.pm", 99);
	GvFILE_HEK(gv_list[6]) = hek1;
	
	GvFILE_HEK(gv_list[5]) = share_hek_hek(hek0);
	
	sv_magic((SV*)(AV*)&sv_list[2], (SV*)gv_list[5], 'I', 0, 0);
	my_mg_RC_off(aTHX_ (SV*)(AV*)&sv_list[2], 'I');
	Newx(sv_list[3].sv_u.svu_pv, sizeof("IO::Handle\000\001")-1, char);
	Copy("IO::Handle\000\001", sv_list[3].sv_u.svu_pv, sizeof("IO::Handle\000\001")-1, char);
	sv_magic((SV*)&sv_list[3], (SV*)(AV*)&sv_list[2], 'i', 0, 0);
	Newx(sv_list[4].sv_u.svu_pv, sizeof("IO::Seekable\000\001")-1, char);
	Copy("IO::Seekable\000\001", sv_list[4].sv_u.svu_pv, sizeof("IO::Seekable\000\001")-1, char);
	sv_magic((SV*)&sv_list[4], (SV*)(AV*)&sv_list[2], 'i', 0, 1);
	Newx(sv_list[5].sv_u.svu_pv, sizeof("Exporter\000\001")-1, char);
	Copy("Exporter\000\001", sv_list[5].sv_u.svu_pv, sizeof("Exporter\000\001")-1, char);
	sv_magic((SV*)&sv_list[5], (SV*)(AV*)&sv_list[2], 'i', 0, 2);
	{
		SV **svp;
		register int gcount;
		AV *av = (AV*)&sv_list[2];	/* IO::File::ISA */
		av_extend(av, 3);
		svp = AvARRAY(av);
		for (gcount=3; gcount<6; gcount++) { *svp++ = (SV*)&sv_list[gcount]; };
		AvFILLp(av) = 2;
	}
	hv1 = gv_stashpvn(pv1, 8, GV_ADD); /* IO::File */
	/* AMT overload table for the stash %IO::File:: hv1 is generated dynamically */
	SvREFCNT(hv1) += 1;
	SvSTASH_set((IO*)&sv_list[1], hv1);
	GvIOp(gv_list[4]) = (IO*)&sv_list[1];
	
	SvFLAGS(PL_stdingv) = 0x8009;
	GvFLAGS(PL_stdingv) = 0x2; 
	GvLINE(PL_stdingv) = 0;
	SvREFCNT(PL_stdingv) = 2;
	GvREFCNT(PL_stdingv) += 1;
	SvFLAGS(PL_stderrgv) = 0x48009;
	GvFLAGS(PL_stderrgv) = 0x2; 
	GvLINE(PL_stderrgv) = 0;
	SvREFCNT(PL_stderrgv) = 12;
	GvREFCNT(PL_stderrgv) += 1;
	gv_list[9] = gv_fetchpvn_flags("3", 1, GV_NOTQUAL|GV_ADD, SVt_PV);
	SvFLAGS(gv_list[9]) = 0x48009;
	GvFLAGS(gv_list[9]) = 0x2; 
	GvLINE(gv_list[9]) = 33;
	SvREFCNT(gv_list[9]) = 3;
	GvREFCNT(gv_list[9]) += 1;
	Newx(sv_list[6].sv_u.svu_pv, sizeof("perl.exe\000\001")-1, char);
	Copy("perl.exe\000\001", sv_list[6].sv_u.svu_pv, sizeof("perl.exe\000\001")-1, char);
	sv_magic((SV*)&sv_list[6], (SV*)gv_list[9], '\000', 0, 3);
	my_mg_RC_off(aTHX_ (SV*)&sv_list[6], '\000');
	GvSVn(gv_list[9]) = (SV*)&sv_list[6];
	hek2 = share_hek("C:/Users/natha/Desktop/strawberry-perl-5.32.0.1-64bit-portable/perl/vendor/lib/Portable/FileSpec.pm", 99);
	GvFILE_HEK(gv_list[9]) = hek2;
	
	gv_list[10] = gv_fetchpvn_flags("2", 1, GV_NOTQUAL|GV_ADD, SVt_PV);
	SvFLAGS(gv_list[10]) = 0x48009;
	GvFLAGS(gv_list[10]) = 0x2; 
	GvLINE(gv_list[10]) = 202;
	SvREFCNT(gv_list[10]) = 17;
	GvREFCNT(gv_list[10]) += 1;
	Newx(sv_list[7].sv_u.svu_pv, sizeof("ccross.c\000\001")-1, char);
	Copy("ccross.c\000\001", sv_list[7].sv_u.svu_pv, sizeof("ccross.c\000\001")-1, char);
	sv_magic((SV*)&sv_list[7], (SV*)gv_list[10], '\000', 0, 2);
	my_mg_RC_off(aTHX_ (SV*)&sv_list[7], '\000');
	GvSVn(gv_list[10]) = (SV*)&sv_list[7];
	GvFILE_HEK(gv_list[10]) = share_hek_hek(hek1);
	
	gv_list[11] = gv_fetchpvn_flags("1", 1, GV_NOTQUAL|GV_ADD, SVt_PV);
	SvFLAGS(gv_list[11]) = 0x48009;
	GvFLAGS(gv_list[11]) = 0x2; 
	GvLINE(gv_list[11]) = 108;
	SvREFCNT(gv_list[11]) = 102;
	GvREFCNT(gv_list[11]) += 1;
	sv_list[8].sv_u.svu_pv = Perl_savepvn(aTHX_ STR_WITH_LEN("3"));
	sv_magic((SV*)&sv_list[8], (SV*)gv_list[11], '\000', 0, 1);
	my_mg_RC_off(aTHX_ (SV*)&sv_list[8], '\000');
	GvSVn(gv_list[11]) = (SV*)&sv_list[8];
	hek3 = share_hek("C:/Users/natha/Desktop/strawberry-perl-5.32.0.1-64bit-portable/perl/lib/B.pm", 76);
	GvFILE_HEK(gv_list[11]) = hek3;
	
	gv_list[12] = gv_fetchpvn_flags("0", 1, GV_NOTQUAL|GV_ADD, SVt_PV);
	SvFLAGS(gv_list[12]) = 0x48009;
	GvFLAGS(gv_list[12]) = 0x2; 
	GvLINE(gv_list[12]) = 0;
	SvREFCNT(gv_list[12]) = 3;
	GvREFCNT(gv_list[12]) += 1;
	GvFILE_HEK(gv_list[12]) = share_hek_hek(hek0);
	
	/* done extras */
	/* END block */
	/* startpoints */
	PL_main_root = (OP*)&listop_list[0];
	PL_main_start = &op_list[0];
	PL_initav = (AV*)Nullsv;
	PL_endav = (AV*)Nullsv;
	/* honor -w */
	PL_dowarn = ( 0 ) ? G_WARN_ON : G_WARN_OFF;
	/* curpad names */
	{
		PADNAME **svp;
		PADNAMELIST *padnl = &padnamelist_list[0];
		Newxz(svp, 2, PADNAME *);
		PadnamelistARRAY(padnl) = svp;
		*svp++ = (PADNAME*)&padname_8_list[0];
		*svp++ = (PADNAME*)&padname_8_list[1];
	}
	/* curpad syms */
	hek4 = share_hek("vars.pm", 7);
	sv_list[10].sv_u.svu_pv = HEK_KEY(hek4);
	{
		SV **svp;
		AV *av = (AV*)&sv_list[9];	/* curpad_syms */
		av_extend(av, 3);
		svp = AvARRAY(av);
		*svp++ = (SV*)Nullsv;
		*svp++ = (SV*)&sv_list[10];
		AvFILLp(av) = 1;
	}
	/* %INC */
	{	HE **a;
	#ifdef PERL_USE_LARGE_HV_ALLOC
		Newxz(a, PERL_HV_ARRAY_ALLOC_BYTES(64) + sizeof(struct xpvhv_aux), HE*);
	#else
		Newxz(a, 64 + sizeof(struct xpvhv_aux), HE*);
	#endif
		HvARRAY(&sv_list[11]) = a;
		HvRITER_set(&sv_list[11], -1);
	}
	{
		HV *hv = (HV*)&sv_list[11];
		hv_store(hv, "Carp.pm", 7, &sv_list[12], 0);
	}
	HvTOTALKEYS((HV*)&sv_list[11]) = 1;
	/* cross @INC */
	sv_list[14].sv_u.svu_pv = Perl_savepvn(aTHX_ STR_WITH_LEN("/usr/lib/cperl/site_cperl/5.29.1"));
	sv_list[15].sv_u.svu_pv = Perl_savepvn(aTHX_ STR_WITH_LEN("/usr/lib/cperl/site_cperl/5.29.1/armv4l-linux"));
	Newx(sv_list[16].sv_u.svu_pv, sizeof("/usr/lib/cperl/5.29.1/armv4l-linux\000\001")-1, char);
	Copy("/usr/lib/cperl/5.29.1/armv4l-linux\000\001", sv_list[16].sv_u.svu_pv, sizeof("/usr/lib/cperl/5.29.1/armv4l-linux\000\001")-1, char);
	Newx(sv_list[17].sv_u.svu_pv, sizeof("/usr/lib/cperl/5.29.1\000\001")-1, char);
	Copy("/usr/lib/cperl/5.29.1\000\001", sv_list[17].sv_u.svu_pv, sizeof("/usr/lib/cperl/5.29.1\000\001")-1, char);
	{
		SV **svp;
		register int gcount;
		AV *av = (AV*)&sv_list[13];	/* main::INC */
		av_extend(av, 4);
		svp = AvARRAY(av);
		for (gcount=14; gcount<18; gcount++) { *svp++ = (SV*)&sv_list[gcount]; };
		AvFILLp(av) = 3;
	}
	GvHV(PL_incgv) = (HV*)&sv_list[11];
	GvAV(PL_incgv) = (AV*)&sv_list[13];
	PL_curpad = AvARRAY((AV*)&sv_list[9]);
	PL_comppad = (AV*)&sv_list[9];
	PL_stack_sp = PL_stack_base;
	PadlistNAMES(CvPADLIST(PL_main_cv)) = PL_comppad_name = &padnamelist_list[0]; /* namepad */
	PadlistARRAY(CvPADLIST(PL_main_cv))[1] = (PAD*)(AV*)&sv_list[9]; /* curpad */
	/* B::C specific: prepend static svs to arena for sv_clean_objs */
	if (&sv_list != (void *)PL_sv_arenaroot)
	    SvANY(&sv_list[0]) = (void *)PL_sv_arenaroot;
	PL_sv_arenaroot = &sv_list[0];
}
PERL_STATIC_INLINE int perl_init(pTHX)
{
	perl_init0(aTHX);
	perl_init_aaaa(aTHX);
	return 0;
}
static void perl_init1_aaaa(pTHX)
{
	dVAR;
}
PERL_STATIC_INLINE int perl_init1(pTHX)
{
	perl_init1_aaaa(aTHX);
	return 0;
}
static void perl_init2_aaaa(pTHX)
{
	dVAR;
}
PERL_STATIC_INLINE int perl_init2(pTHX)
{
	perl_init2_aaaa(aTHX);
	return 0;
}


EXTERN_C void destruct_main ( PerlInterpreter *my_perl ) {
    volatile signed char destruct_level = PL_perl_destruct_level;
    const char * const s = PerlEnv_getenv("PERL_DESTRUCT_LEVEL");
    dVAR;

    /* set all our static pv and hek to &PL_sv_undef for perl_destruct() */
    Safefree(PadnamelistARRAY(&padnamelist_list[0]));
    PadnamelistMAX(&padnamelist_list[0]) = 0;
    PadnamelistREFCNT(&padnamelist_list[0]) = 0;
    PadnameREFCNT(&padname_8_list[0]) = 0;
    PadnameREFCNT(&padname_8_list[1]) = 0;
    SvFAKE_off(&sv_list[10]);
}

/* yanked from perl.c */
static void
xs_init(pTHX)
{
	char *file = __FILE__;
	dTARG; dSP; dVAR; CV * cv;
/* XS bootstrapping code*/
	SAVETMPS;
	targ=sv_newmortal();
#ifdef USE_DYNAMIC_LOADING
	PUSHMARK(sp);
	XPUSHp("DynaLoader", 10);
	PUTBACK;
	cv = newXS("DynaLoader::boot_DynaLoader", boot_DynaLoader, file);
	boot_DynaLoader(aTHX_ cv);
	SPAGAIN;
#endif
	FREETMPS;
/* end XS bootstrapping code */
}


static void
dl_init(pTHX)
{
	char *file = __FILE__;
}

/* if USE_IMPLICIT_SYS, we need a 'real' exit */
#if defined(exit)
#undef exit
#endif

int
main(int argc, char **argv, char **env)
{
    int exitstatus;
    int i;
    char **fakeargv;
    int options_count;
    PerlInterpreter *my_perl;

#ifdef PERL_GLOBAL_STRUCT
    struct perl_vars *my_vars = Perl_init_global_struct(aTHX);
#  ifdef PERL_GLOBAL_STRUCT_PRIVATE
    int veto;
    my_plvarsp = my_vars;
#  endif
#endif

    PERL_SYS_INIT3(&argc,&argv,&env);

#ifdef WIN32
#define PL_do_undump 0
#endif
    if (!PL_do_undump) {
	my_perl = perl_alloc();
	if (!my_perl)
	    exit(1);
	perl_construct( my_perl );
	PL_perl_destruct_level = 0;
    }
#ifdef USE_ITHREADS
    if (!*PL_regex_pad) {
      /* Someone is overwriting regex_pad since 5.15, but not on -fno-warnings */
      PL_regex_padav = newAV();
#if PERL_VERSION > 10
      av_push(PL_regex_padav, newSVpvs("")); /* First entry is empty */
#else
      av_push(PL_regex_padav, newSViv(0));
#endif
      PL_regex_pad = AvARRAY(PL_regex_padav);
    }
    for( i = 0; i < 433; ++i ) {
        av_push( PL_regex_padav, newSViv(0) );
    }
    PL_regex_pad = AvARRAY( PL_regex_padav );
#endif
    PL_exit_flags |= PERL_EXIT_DESTRUCT_END;
#ifndef PERL_USE_SAFE_PUTENV
    PL_use_safe_putenv = 0;
#endif
#ifdef ALLOW_PERL_OPTIONS
#define EXTRA_OPTIONS 3
#else
#define EXTRA_OPTIONS 4
#endif /* ALLOW_PERL_OPTIONS */
    Newx(fakeargv, argc + EXTRA_OPTIONS + 1, char *);
    fakeargv[0] = argv[0];
    fakeargv[1] = "-e";
    fakeargv[2] = "";
    options_count = 3;
#ifndef ALLOW_PERL_OPTIONS
    fakeargv[options_count] = "--";
    ++options_count;
#endif /* ALLOW_PERL_OPTIONS */
    for (i = 1; i < argc; i++)
	fakeargv[i + options_count - 1] = argv[i];
    fakeargv[argc + options_count - 1] = 0;

    exitstatus = perl_parse(my_perl, xs_init, argc + options_count - 1,
			    fakeargv, env);
    if (exitstatus)
	exit( exitstatus );

    TAINT;
    sv_setpv_mg(get_svs("0", GV_ADD|GV_NOTQUAL), argv[0]);
    CopFILE_set(&PL_compiling, argv[0]);
    PL_hints = 256;
    sv_setpv_mg(get_svs("", GV_ADD|GV_NOTQUAL), "/usr/bin/perl"); /* $^X */
    TAINT_NOT;

    #if PERL_VERSION < 10 || ((PERL_VERSION == 10) && (PERL_SUBVERSION < 1))
      PL_compcv = 0;
    #else
      PL_compcv = MUTABLE_CV(newSV_type(SVt_PVCV));
      CvUNIQUE_on(PL_compcv);
      CvPADLIST(PL_compcv) = pad_new(0);
    #endif
  /* our special compiled init */
    perl_init(aTHX);
    perl_init1(aTHX);
    dl_init(aTHX);
    perl_init2(aTHX);
    exitstatus = perl_run( my_perl );
    destruct_main( my_perl );
  {
    volatile signed char destruct_level = PL_perl_destruct_level;
    const char * const s = PerlEnv_getenv("PERL_DESTRUCT_LEVEL");
#define RITER_T I32
#define HVMAX_T STRLEN
    /* Avoid Unbalanced string table refcount warning with PERL_DESTRUCT_LEVEL=2 */
    if (s) {
        const int i = atoi(s);
        if (destruct_level < i) destruct_level = i;
    }
    if (destruct_level >= 1) {
        const HVMAX_T max = HvMAX(PL_strtab);
	HE * const * const array = HvARRAY(PL_strtab);
	RITER_T riter = 0;
	HE *hent = array[0];
	for (;;) {
	    if (hent) {
		HE * const next = HeNEXT(hent);
                if (!HEK_STATIC(&((struct shared_he*)hent)->shared_he_hek))
                    Safefree(hent);
		hent = next;
	    }
	    if (!hent) {
		if (++riter > max)
		    break;
		hent = array[riter];
	    }
        }
        /* Silence strtab refcnt warnings during global destruction */
        Zero(HvARRAY(PL_strtab), max, HE*);
        /* NULL the HEK "dfs" */
#if PERL_VERSION > 10
        PL_registered_mros = (HV*)&PL_sv_undef;
        CopHINTHASH_set(&PL_compiling, NULL);
#endif
    }

#if PERL_VERSION > 7
    if (DEBUG_D_TEST) {
        SV* sva;
        PerlIO_printf(Perl_debug_log, "sv[0]: 0x%p, sv_arenaroot: 0x%p, sva->any: 0x%p\n",
                      SvANY(&sv_list[0]), PL_sv_arenaroot, SvANY(PL_sv_arenaroot));
        for (sva = PL_sv_arenaroot;
             sva;
	     /* avoid cycles */
             sva = (sva == (SV*)SvANY(sva)) ? NULL : (SV*)SvANY(sva))
        {
            PerlIO_printf(Perl_debug_log, "sv_arena: 0x%p - 0x%p (%lu)\n",
              sva, sva+SvREFCNT(sva), (long)SvREFCNT(sva));
        }
    }
#endif
  }
    perl_destruct( my_perl );
    perl_free( my_perl );

    PERL_SYS_TERM();

    exit( exitstatus );
}
