////
// [app_colors.dart] puro app er central color palette — Cobalt Blue, Obsidian Glass, Pastel Bento cards ar semantic status color
//
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

// Healthbook Color System — Cobalt Blue · Crisp White · Obsidian Slate · Tonal Pastel Cards + Liquid Glass

////
// primary brand + obsidian glass tokens (navbar ar sob dark button/pill er unified color)
//
const Color kPrimaryBlue = Color(0xFF3C64F9);
const Color kPrimaryBlueSoft = Color(0xFFEEF2FF);
const Color kInkBlack = Color(0xFF141519);
const Color kObsidianStart = Color(0xFF141519);
const Color kObsidianEnd = Color(0xFF1B2030);
const Color kObsidianSurface = Color(0xFF191D2B); // navbar dark glass er exact midnight-slate blend
const Color kObsidianRim = Color(0x24FFFFFF);
//

////
// tetradic pastel accents & tonal card surfaces (high-contrast dark text + frosted glass badges)
//
const Color kMint = Color(0xFFB4F8A5);
const Color kMintCardStart = Color(0xFFE2FDE0);
const Color kMintCardEnd = Color(0xFFC3F7BC);
const Color kMintSoft = Color(0xFFEBFCE7);
const Color kMintText = Color(0xFF15803D);
const Color kMintInk = Color(0xFF1F5432);

const Color kPeach = Color(0xFFFFCCA3);
const Color kPeachCardStart = Color(0xFFFFECDC);
const Color kPeachCardEnd = Color(0xFFFFD4B0);
const Color kPeachSoft = Color(0xFFFFF3E8);
const Color kPeachText = Color(0xFFC2410C);
const Color kPeachInk = Color(0xFF6B3A1E);

const Color kSky = Color(0xFFA8DCFF);
const Color kSkyCardStart = Color(0xFFE0F3FF);
const Color kSkyCardEnd = Color(0xFFBEE3FF);
const Color kSkySoft = Color(0xFFECF7FF);
const Color kSkyText = Color(0xFF0369A1);
const Color kSkyInk = Color(0xFF1D4D6B);

const Color kLavender = Color(0xFFD5BFFF);
const Color kLavenderCardStart = Color(0xFFEDE4FF);
const Color kLavenderCardEnd = Color(0xFFD9C6FF);
const Color kLavenderAccent = Color(0xFFAB80F6);
const Color kLavenderSoft = Color(0xFFF3EEFF);
const Color kLavenderText = Color(0xFF6D28D9);
const Color kLavenderInk = Color(0xFF45336B);
//

////
// secondary & compatibility tokens (auth, clinical & map accents)
//
const Color kIndigoDark = Color(0xFF162033);
const Color kIndigoMid = Color(0xFF283A5E);
const Color kIndigoAccent = kPrimaryBlue;
const Color kIndigoSoft = Color(0xFFEEF3FF);
const Color kIndigo = Color(0xFF4F46E5);
const Color kIndigoText = Color(0xFF3730A3);
const Color kDoctorHeroStart = Color(0xFF0F172A);
const Color kDoctorHeroEnd = Color(0xFF1E2D52);
const Color kDoctorCanvas = Color(0xFFF5F6F8);

const Color kTeal = Color(0xFF0D9488);
const Color kTealSoft = Color(0xFFE6F7F5);
const Color kTealText = Color(0xFF0F766E);
const Color kTealOnDark = Color(0xFF2DD4BF);

const Color kOrange = Color(0xFFF26522);
const Color kOrangeSoft = kPeachSoft;
const Color kOrangeText = kPeachText;
const Color kOrangeOnDark = Color(0xFFFB923C);
//

////
// surfaces, borders & typography
//
const Color kCanvas = Color(0xFFF5F6F8);
const Color kWarmCanvas = Color(0xFFF3F5FA);
const Color kCard = Color(0xFFFFFFFF);
const Color kBorder = Color(0xFFE7EAF2);

const Color kTextDark = Color(0xFF141519);
const Color kTextSub = Color(0xFF5E6678);
const Color kTextMuted = Color(0xFF8E96A8);
//

////
// semantic status colors
//
const Color kTextSuccess = Color(0xFF15803D);
const Color kBgSuccess = kMintSoft;
const Color kTextWarning = kPeachText;
const Color kBgWarning = kPeachSoft;
const Color kTextDanger = Color(0xFFDC2626);
const Color kBgDanger = Color(0xFFFEE2E2);
//


// bottom white bar
//// ctrl + shift + r
// replace SystemUiOverlayStyle.dark with kWhiteBars


const SystemUiOverlayStyle kWhiteBars = SystemUiOverlayStyle(
  statusBarColor: Colors.white,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light, // iOS
  systemNavigationBarColor: Colors.white,
  systemNavigationBarDividerColor: Colors.white,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarContrastEnforced: false,
);