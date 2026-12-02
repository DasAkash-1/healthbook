import 'package:flutter/material.dart';

// Healthbook Color System — 88% Crisp White/Mist/Obsidian · 10% Cobalt Blue · 2% Tetradic Pastels

// Primary Brand Cobalt Blue (Hero cards, primary CTAs, active nav, selected pin)
const Color kPrimaryBlue = Color(0xFF3C64F9);
const Color kPrimaryBlueSoft = Color(0xFFEEF2FF);
const Color kInkBlack = Color(0xFF141519);

// Tetradic Pastel Micro-Accents (crisp dark icon inside pastel circle -> WCAG AAA contrast)
const Color kMint = Color(0xFFB4F8A5);       // verified checkmarks, active patients, positive metrics
const Color kMintSoft = Color(0xFFEBFCE7);
const Color kMintText = Color(0xFF15803D);

const Color kPeach = Color(0xFFFFCCA3);      // pending requests, vitals/BMI, reminders
const Color kPeachSoft = Color(0xFFFFF3E8);
const Color kPeachText = Color(0xFFC2410C);

const Color kSky = Color(0xFFA8DCFF);        // lab tests, upcoming sessions, open slots
const Color kSkySoft = Color(0xFFECF7FF);
const Color kSkyText = Color(0xFF0369A1);

const Color kLavender = Color(0xFFD5BFFF);   // medicines, schedule highlights, secondary badges
const Color kLavenderAccent = Color(0xFFAB80F6);
const Color kLavenderSoft = Color(0xFFF3EEFF);
const Color kLavenderText = Color(0xFF6D28D9);

// Secondary & Compatibility Tokens (Auth, Clinical & Map accents)
const Color kIndigoDark = Color(0xFF162033);
const Color kIndigoMid = Color(0xFF283A5E);
const Color kIndigoAccent = kPrimaryBlue;
const Color kIndigoSoft = kLavenderSoft;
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

// Surfaces & Neutrals (Pure white canvas + whisper-soft mist cards)
const Color kCanvas = Color(0xFFF5F6F8);
const Color kWarmCanvas = Color(0xFFFFFFFF);
const Color kCard = Color(0xFFFFFFFF);
const Color kBorder = Color(0xFFE7EAF2);

// Typography
const Color kTextDark = Color(0xFF141519);
const Color kTextSub = Color(0xFF5E6678);
const Color kTextMuted = Color(0xFF8E96A8);

// Semantic Status Colors
const Color kTextSuccess = Color(0xFF15803D);
const Color kBgSuccess = kMintSoft;
const Color kTextWarning = kPeachText;
const Color kBgWarning = kPeachSoft;
const Color kTextDanger = Color(0xFFDC2626);
const Color kBgDanger = Color(0xFFFEE2E2);
