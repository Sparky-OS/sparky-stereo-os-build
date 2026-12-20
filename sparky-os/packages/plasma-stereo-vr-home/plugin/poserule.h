/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <cstdint>
#include <string>

/**
 * The time rule of a usable pose, as the protocol page states it once (skill 3d-to-vr,
 * references/tracked-view-of-desktop-windows.md): "an uncertainty of at most 50 ms, a capture time not after now
 * plus the uncertainty, an age of at most 100 ms". KRdp enforces the 50 ms and says so in its journal (its ClockSync's
 * MaxUncertaintyNs); this reader keeps the same rule, as the OpenXR runtime's (target_rdp_head.c) does.
 * A capture up to its uncertainty ahead of now is a good pose of age zero: the two clocks are known only that well.
 * No subtraction here can wrap: a time ahead of now is never subtracted from now (row 1301, continuation 3).
 * Plain C++ with no Qt, so the home's rows and the relay rig judge poses with this very header.
 */
namespace PoseRule
{
constexpr std::uint64_t MaxUncertaintyNs = 50'000'000;
constexpr std::uint64_t MaxAgeNs = 100'000'000;

enum class Verdict {
    Usable,
    Uncertain, // uncertain by more than MaxUncertaintyNs
    FromTheFuture, // ahead of now by more than its own uncertainty
    TooOld, // older than MaxAgeNs
};

struct Judged {
    Verdict verdict;
    std::uint64_t ageNs; // 0 for a capture at or ahead of now
    std::uint64_t aheadNs; // 0 for a capture at or before now
};

constexpr Judged judge(std::uint64_t capture, std::uint64_t uncertainty, std::uint64_t now)
{
    if (uncertainty > MaxUncertaintyNs) {
        return {Verdict::Uncertain, 0, 0};
    }
    if (capture > now) {
        const std::uint64_t ahead = capture - now;
        return {ahead > uncertainty ? Verdict::FromTheFuture : Verdict::Usable, 0, ahead};
    }
    const std::uint64_t age = now - capture;
    return {age > MaxAgeNs ? Verdict::TooOld : Verdict::Usable, age, 0};
}

// The figure of a refusal that says a time is above a limit (the journal's "uncertain by", "ahead", "old"): one decimal
// of a ms, or as many more (up to the nanosecond) as it takes for the figure to be above the limit, cut and never
// rounded up, so 50.000001 ms is never said as "50 ms" beside a rule of "at most 50 ms" (row 1301, continuation 4).
#define POSERULE_MS_ABOVE 1
constexpr int decimalsAbove(std::uint64_t ns, std::uint64_t limitNs)
{
    std::uint64_t unit = 100'000; // 0.1 ms
    int decimals = 1;
    while (decimals < 6 && ns / unit * unit <= limitNs) {
        unit /= 10;
        ++decimals;
    }
    return decimals;
}
inline std::string msCut(std::uint64_t ns, int decimals)
{
    std::uint64_t unit = 1'000'000, scale = 1;
    for (int i = 0; i < decimals; ++i) {
        unit /= 10;
        scale *= 10;
    }
    const std::uint64_t cut = ns / unit;
    std::string fraction = std::to_string(cut % scale);
    fraction.insert(0, static_cast<std::size_t>(decimals) - fraction.size(), '0');
    return std::to_string(cut / scale) + '.' + fraction;
}
inline std::string msAbove(std::uint64_t ns, std::uint64_t limitNs)
{
    return msCut(ns, decimalsAbove(ns, limitNs));
}

// the page's cases, checked where the rule is compiled
static_assert(judge(1'001'000'000, 50'000'000, 1'000'000'000).verdict == Verdict::Usable); // 1 ms ahead, 50 ms uncertain
static_assert(judge(1'049'000'000, 50'000'000, 1'000'000'000).verdict == Verdict::Usable); // 49 ms ahead
static_assert(judge(1'051'000'000, 50'000'000, 1'000'000'000).verdict == Verdict::FromTheFuture); // 51 ms ahead
static_assert(judge(1'000'000'000, 50'000'000, 1'000'000'000).verdict == Verdict::Usable); // now
static_assert(judge(900'000'000, 50'000'000, 1'000'000'000).verdict == Verdict::Usable); // 100 ms old
static_assert(judge(899'999'999, 50'000'000, 1'000'000'000).verdict == Verdict::TooOld); // older than 100 ms
static_assert(judge(1'000'000'000, 50'000'001, 1'000'000'000).verdict == Verdict::Uncertain);
}
