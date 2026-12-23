import Foundation

/// Vietnamese lunar calendar conversion (Hồ Ngọc Đức algorithm, UTC+7).
/// Verified: 17/2/2026 = 1/1 Bính Ngọ, 23/12/2026 = 15/11, 25/9/2026 = 15/8.
struct LunarDate: Equatable {
    var day: Int
    var month: Int
    var year: Int
    var isLeapMonth: Bool

    var canChi: String {
        let can = ["Giáp", "Ất", "Bính", "Đinh", "Mậu", "Kỷ", "Canh", "Tân", "Nhâm", "Quý"]
        let chi = ["Tý", "Sửu", "Dần", "Mão", "Thìn", "Tỵ", "Ngọ", "Mùi", "Thân", "Dậu", "Tuất", "Hợi"]
        return "\(can[(year + 6) % 10]) \(chi[(year + 8) % 12])"
    }
    var label: String? {
        if day == 1 { return "Mùng 1" }
        if day == 15 { return "Ngày rằm" }
        return nil
    }
    var text: String { "\(day)/\(month)\(isLeapMonth ? " nhuận" : "") âm lịch" }
}

enum LunarCalendar {
    private static let tz = 7.0

    static func from(_ date: Date) -> LunarDate {
        let c = Calendar.current.dateComponents([.day, .month, .year], from: date)
        return solarToLunar(day: c.day!, month: c.month!, year: c.year!)
    }

    /// Days until next Tết (lunar 1/1), nil if more than 60 days away.
    static func daysUntilTet(from date: Date = Date()) -> Int? {
        let cal = Calendar.current
        let start = cal.startOfDay(for: date)
        for offset in 0...400 {
            guard let d = cal.date(byAdding: .day, value: offset, to: start) else { continue }
            let l = from(d)
            if l.day == 1 && l.month == 1 {
                return offset <= 60 ? offset : nil
            }
        }
        return nil
    }

    // MARK: - Hồ Ngọc Đức algorithm

    private static func jdFromDate(_ dd: Int, _ mm: Int, _ yy: Int) -> Int {
        let a = (14 - mm) / 12
        let y = yy + 4800 - a
        let m = mm + 12 * a - 3
        var jd = dd + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045
        if jd < 2299161 {
            jd = dd + (153 * m + 2) / 5 + 365 * y + y / 4 - 32083
        }
        return jd
    }

    private static func newMoon(_ k: Int) -> Double {
        let t = Double(k) / 1236.85
        let t2 = t * t
        let t3 = t2 * t
        let dr = Double.pi / 180
        var jd1 = 2415020.75933 + 29.53058868 * Double(k) + 0.0001178 * t2 - 0.000000155 * t3
        jd1 += 0.00033 * sin((166.56 + 132.87 * t - 0.009173 * t2) * dr)
        let m = 359.2242 + 29.10535608 * Double(k) - 0.0000333 * t2 - 0.00000347 * t3
        let mpr = 306.0253 + 385.81691806 * Double(k) + 0.0107306 * t2 + 0.00001236 * t3
        let f = 21.2964 + 390.67050646 * Double(k) - 0.0016528 * t2 - 0.00000239 * t3
        let c1 = (0.1734 - 0.000393 * t) * sin(m * dr) + 0.0021 * sin(2 * m * dr)
            - 0.4068 * sin(mpr * dr) + 0.0161 * sin(2 * mpr * dr) - 0.0004 * sin(3 * mpr * dr)
            + 0.0104 * sin(2 * f * dr) - 0.0051 * sin((m + mpr) * dr) - 0.0074 * sin((m - mpr) * dr)
            + 0.0004 * sin((2 * f + m) * dr) - 0.0004 * sin((2 * f - m) * dr)
            - 0.0006 * sin((2 * f + mpr) * dr) + 0.0010 * sin((2 * f - mpr) * dr)
            + 0.0005 * sin((2 * mpr + m) * dr)
        let deltat: Double
        if t < -11 {
            deltat = 0.001 + 0.000839 * t + 0.0002261 * t2 - 0.00000845 * t3 - 0.000000081 * t * t3
        } else {
            deltat = -0.000278 + 0.000265 * t + 0.000262 * t2
        }
        return jd1 + c1 - deltat
    }

    private static func sunLongitude(_ jdn: Double) -> Double {
        let t = (jdn - 2451545.5) / 36525
        let t2 = t * t
        let dr = Double.pi / 180
        let m = 357.52910 + 35999.05030 * t - 0.0001559 * t2 - 0.00000048 * t * t2
        let l0 = 280.46645 + 36000.76983 * t + 0.0003032 * t2
        let dl = (1.914600 - 0.004817 * t - 0.000014 * t2) * sin(m * dr)
            + (0.019993 - 0.000101 * t) * sin(2 * m * dr) + 0.000290 * sin(3 * m * dr)
        var l = (l0 + dl) * dr
        l = l - 2 * Double.pi * floor(l / (2 * Double.pi))
        return l
    }

    private static func newMoonDay(_ k: Int) -> Int {
        Int(floor(newMoon(k) + 0.5 + tz / 24))
    }

    private static func sunLongitudeSector(_ jdn: Int) -> Int {
        Int(floor(sunLongitude(Double(jdn) - 0.5 - tz / 24) / Double.pi * 6))
    }

    private static func lunarMonth11(_ yy: Int) -> Int {
        let off = jdFromDate(31, 12, yy) - 2415021
        let k = Int(floor(Double(off) / 29.530588853))
        var nm = newMoonDay(k)
        if sunLongitudeSector(nm) >= 9 {
            nm = newMoonDay(k - 1)
        }
        return nm
    }

    private static func leapMonthOffset(_ a11: Int) -> Int {
        let k = Int(floor((Double(a11) - 2415021.076998695) / 29.530588853 + 0.5))
        var last = 0
        var i = 1
        var arc = sunLongitudeSector(newMoonDay(k + i))
        repeat {
            last = arc
            i += 1
            arc = sunLongitudeSector(newMoonDay(k + i))
        } while arc != last && i < 14
        return i - 1
    }

    static func solarToLunar(day dd: Int, month mm: Int, year yy: Int) -> LunarDate {
        let dayNumber = jdFromDate(dd, mm, yy)
        let k = Int(floor((Double(dayNumber) - 2415021.076998695) / 29.530588853))
        var monthStart = newMoonDay(k + 1)
        if monthStart > dayNumber {
            monthStart = newMoonDay(k)
        }
        var a11 = lunarMonth11(yy)
        var b11 = a11
        if a11 >= monthStart {
            a11 = lunarMonth11(yy - 1)
        } else {
            b11 = lunarMonth11(yy + 1)
        }
        let lunarDay = dayNumber - monthStart + 1
        let diff = Int(floor(Double(monthStart - a11) / 29))
        var lunarLeap = false
        var lunarMonth = diff + 11
        if b11 - a11 > 365 {
            let leapDiff = leapMonthOffset(a11)
            if diff >= leapDiff {
                lunarMonth = diff + 10
                if diff == leapDiff { lunarLeap = true }
            }
        }
        if lunarMonth > 12 { lunarMonth -= 12 }
        // Lunar year naming: months 11/12 falling in Jan–Mar belong to the
        // lunar year that began the previous Tết.
        var lunarYear = yy
        if lunarMonth >= 11 && mm <= 3 { lunarYear = yy - 1 }
        return LunarDate(day: lunarDay, month: lunarMonth, year: lunarYear, isLeapMonth: lunarLeap)
    }
}
