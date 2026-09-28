SELECT driver_id "드라이버ID",forename ||' '|| surname "이름", nationality "국적", DOB "생년월일", car_number "차 번호"
FROM drivers
WHERE car_number is not NULL;


SELECT nationality "국적",constructor_id "팀ID", name "팀명"
FROM constructors
ORDER BY nationality, name;

SELECT nationality "국가", COUNT(*) "국가별 팀 개수"
FROM constructors
GROUP BY nationality
ORDER BY COUNT(*) DESC;

SELECT  r.name "대회이름", r.year "개최년도", r.round "라운드", r.circuit_id "서킷ID", c.name "서킷이름", c.country "개최나라", c.location "개최도시"
FROM races r
JOIN circuits c ON r.circuit_id = c.circuit_id
WHERE r.year >= 2020 AND r.year <= 2026
ORDER BY r.year DESC, r.round;


SELECT ra.name "대회이름", ra.year "개최년도", c.location||' '||c.country "개최도시", c.name "서킷이름", con.name "우승팀",
d.forename||' '||d.surname "우승자",re.car_number "차번호", d.nationality "국적", re.time "총 기록", re.fastest_lap_time "최고 랩타임", re.fastest_lap_speed "최고속도"
FROM results re
JOIN constructors con ON re.constructor_id = con.constructor_id
JOIN races ra ON re.race_id = ra.race_id
JOIN circuits c ON ra.circuit_id = c.circuit_id
JOIN drivers d ON re.driver_id = d.driver_id
WHERE ra.year >= 2020 AND 2026 >= ra.year
AND re.position = 1
ORDER BY ra.year;

-- 최다 우승팀
SELECT con.name "팀이름", COUNT(*) "우승횟수"
FROM results r
JOIN constructors con ON r.constructor_id = con.constructor_id
WHERE r.position_order = 1
GROUP BY con.constructor_id, con.name
ORDER BY COUNT(*) DESC;

-- 최다 우승자
SELECT d.forename||' '||d.surname "드라이버 이름", COUNT(*) "우승횟수"
FROM results r
JOIN drivers d ON r.driver_id = d.driver_id
WHERE r.position_order = 1
GROUP BY d.driver_id, d.forename, d.surname
ORDER BY COUNT(*) DESC;

-- top3 퀄리 포지션
SELECT ra.year "년도", ra.name "레이스명", ra.round "라운드", d.forename||' '||d.surname "드라이버 이름",
c.name "팀이름", q.car_number "차 번호", q.position "예선 순위",
CASE
WHEN r.position IS NULL
THEN r.position_order || ' (' ||r.position_text||')'
ELSE TO_CHAR(r.position)
END "최종 순위"
FROM qualifying q
JOIN drivers d ON d.driver_id = q.driver_id
JOIN races ra ON ra.race_id = q.race_id
JOIN constructors c ON c.constructor_id = q.constructor_id
JOIN results r ON r.race_id = q.race_id AND r.driver_id = q.driver_id
WHERE q.position <= 3 AND ra.year BETWEEN 2020 AND 2026
ORDER BY ra.year, ra.round, q.position;

-- 예선 순위에 따른 우승률, 포디움률, 리타이어률
SELECT q.position "예선 순위",
COUNT(*)   "경기 수",
ROUND(AVG(CASE WHEN r.position_order = 1 THEN 1 ELSE 0 END) * 100, 1) "우승률(%)",
ROUND(AVG(CASE WHEN r.position_order <= 3 THEN 1 ELSE 0 END) * 100, 1) "포디움률(%)",
ROUND(AVG(r.position_order), 1) "평균 최종순위",
ROUND(AVG(CASE WHEN r.position IS NULL THEN 1 ELSE 0 END) * 100, 1) "리타이어율(%)"
FROM qualifying q
JOIN results r ON r.race_id = q.race_id AND r.driver_id = q.driver_id
JOIN races ra  ON ra.race_id = q.race_id
WHERE q.position <= 3
  AND ra.year BETWEEN 2000 AND 2026
GROUP BY q.position
ORDER BY q.position;

-- 서킷별 경기수, 최고랩타임, 속도
-- results 와 JOIN 하면 한 경기가 드라이버 수만큼 행이 되므로 경기수는 COUNT(DISTINCT)
-- fastest_lap_time 은 'm:ss.xxx' 형식의 문자열 → MIN 은 문자열 비교 (형식이 모두 같아서 가능)
-- fastest_lap 기록은 2004년부터 있음 (그 전만 있는 서킷은 '기록없음')
SELECT c.name "서킷 이름", c.country||' '||c.location "위치",
COUNT(DISTINCT ra.race_id) "경기수",
NVL(MIN(r.fastest_lap_time), '기록없음') "최고 랩타임",
NVL(TO_CHAR(MAX(r.fastest_lap_speed)), '기록없음') "최고 속도"
FROM races ra
JOIN circuits c ON ra.circuit_id = c.circuit_id
JOIN results r ON ra.race_id = r.race_id
GROUP BY c.circuit_id, c.name, c.country, c.location
ORDER BY c.country;
