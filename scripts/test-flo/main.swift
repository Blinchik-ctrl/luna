// Самопроверка импорта Flo без симулятора (из корня проекта):
// xcrun swiftc -Onone -o /tmp/flotest Luna/Models/DateUtil.swift Luna/Models/Models.swift Luna/Models/PartnerSnapshot.swift Luna/Engine/CycleEngine.swift Luna/Store/FloImport.swift scripts/test-flo/main.swift && /tmp/flotest
import Foundation
let json = """
{"operationalData":{"cycles":[
 {"period_start_date":"2026-09-01","period_end_date":"2026-09-05","cycle_length":28},
 {"period_start_date":"2026-09-29T00:00:00Z","period_end_date":"2026-10-03T00:00:00Z"}],
 "point_events_manual_v2":[
 {"date":"2026-09-10","category":"Sex","subcategory":"Unprotected"},
 {"date":"2026-09-12","category":"Sex","subcategory":"Protected"},
 {"date":"2026-09-12","category":"Symptom","subcategory":"Headache"},
 {"date":"2026-09-13","category":"Mood","subcategory":"Anxious"},
 {"date":"2026-09-14","category":"BasalTemperature","value":36.7},
 {"date":"2026-09-15","category":"OvulationTest","subcategory":"Positive"},
 {"date":"2026-09-16","category":"Health","subcategory":"Everything is fine"}],
 "user":{"name":"x","created_at":"2025-01-01"}}}
"""
let r = try! FloImport.parse(Data(json.utf8))
print(r.summary)
assert(r.periods == 2)
assert(r.logs["2026-09-03"]?.flow == .medium)
assert(r.logs["2026-10-03"]?.flow == .medium)
assert(r.logs["2026-09-10"]?.sex.first?.protection == Protection.none)
assert(r.logs["2026-09-12"]?.sex.first?.protection == .condom)
assert(r.logs["2026-09-12"]?.symptoms == ["Головная боль"])
assert(r.logs["2026-09-13"]?.moods == ["Тревожное"])
assert(r.logs["2026-09-14"]?.bbt == 36.7)
assert(r.logs["2026-09-15"]?.lh == .positive)
assert(r.logs["2026-09-16"]?.lh == LHTest.none)   // «Health» не должен считаться ЛГ-тестом
assert(r.logs["2025-01-01"] == nil)
do { _ = try FloImport.parse(Data("{}".utf8)); assert(false) } catch {}
print("ok")
