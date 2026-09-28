/* ============================================================
   F1 최종 순위 예측 — SQL로 숫자 데이터의 의미 확인
   선행 조건: f1_schema_ddl_1.sql 실행 + CSV 8개 적재 완료
   SELECT 문만 있음 (데이터 변경 없음). 쿼리 하나씩 Ctrl+Enter 로 실행.

   [1] INNER JOIN      : 숫자 ID(FK) → 레이스 · 드라이버 · 팀 이름
   [2] CASE + GROUP BY : position_text 코드(R, F, W ...) → 의미 + 건수
   [3] NULL · NVL      : position 이 NULL 인 행 = 미완주, position_order 와 비교
   [4] 문자 함수       : 예선 기록 문자열 '1:29.179' → 초(89.179)
   [5] 날짜 함수       : dob, race_date → 레이스 당시 나이, 요일
   [6] 윈도 함수       : driver_standings.points = 레이스 포인트의 시즌 누적합
   ============================================================ */


-- [1] INNER JOIN: 숫자 ID(FK) → 이름 (2024 시즌 1라운드 상위 5명)
SELECT r.race_id, r.driver_id, r.constructor_id,               -- CSV 원본: 숫자
       ra.name                        AS race,                  -- JOIN으로 얻은 의미
       d.forename || ' ' || d.surname AS driver,
       co.name                        AS team,
       r.position_order
FROM   results r
JOIN   races ra        ON ra.race_id        = r.race_id
JOIN   drivers d       ON d.driver_id       = r.driver_id
JOIN   constructors co ON co.constructor_id = r.constructor_id
WHERE  ra.year = 2024 AND ra.round = 1
ORDER  BY r.position_order
FETCH FIRST 5 ROWS ONLY;


-- [2] CASE + GROUP BY: position_text 코드의 의미와 건수
SELECT meaning,
       COUNT(*)        AS n_rows,
       COUNT(position) AS n_with_position        -- 공식 순위(position)가 있는 행 수
FROM  (SELECT position,
              CASE
                  WHEN REGEXP_LIKE(position_text, '^[0-9]+$') THEN '숫자 = 완주 순위'
                  WHEN position_text = 'R' THEN 'R = 리타이어'
                  WHEN position_text = 'F' THEN 'F = 예선 탈락'
                  WHEN position_text = 'W' THEN 'W = 기권'
                  WHEN position_text = 'N' THEN 'N = 순위 미분류'
                  WHEN position_text = 'D' THEN 'D = 실격'
                  WHEN position_text = 'E' THEN 'E = 제외'
              END AS meaning
       FROM   results)
GROUP  BY meaning
ORDER  BY n_rows DESC;


-- [3] NULL · NVL: 미완주 행은 position 이 NULL, position_order 는 항상 값이 있음
--     (2024 호주 GP 15위 이하)
SELECT r.position_order,
       d.code,
       r.grid,
       r.position,
       NVL(TO_CHAR(r.position), '미완주') AS position_label,
       r.position_text,
       r.laps
FROM   results r
JOIN   races ra  ON ra.race_id  = r.race_id
JOIN   drivers d ON d.driver_id = r.driver_id
WHERE  ra.year = 2024 AND ra.round = 3
AND    r.position_order >= 15
ORDER  BY r.position_order;


-- [4] 문자 함수: 예선 기록 문자열 'm:ss.xxx' → 초 (SUBSTR, INSTR, TO_NUMBER)
SELECT q.position AS quali_pos,
       d.code,
       q.q3,
       TO_NUMBER(SUBSTR(q.q3, 1, INSTR(q.q3, ':') - 1)) * 60
     + TO_NUMBER(SUBSTR(q.q3, INSTR(q.q3, ':') + 1))      AS q3_sec
FROM   qualifying q
JOIN   races ra  ON ra.race_id  = q.race_id
JOIN   drivers d ON d.driver_id = q.driver_id
WHERE  ra.year = 2024 AND ra.round = 1
AND    q.position <= 5
ORDER  BY q.position;


-- [5] 날짜 함수: 생년월일 + 레이스 날짜 → 레이스 당시 나이, 요일
SELECT d.code,
       d.dob,
       ra.race_date,
       TO_CHAR(ra.race_date, 'DY', 'NLS_DATE_LANGUAGE=KOREAN') AS race_day,
       TRUNC(MONTHS_BETWEEN(ra.race_date, d.dob) / 12)        AS age_at_race
FROM   results r
JOIN   races ra  ON ra.race_id  = r.race_id
JOIN   drivers d ON d.driver_id = r.driver_id
WHERE  ra.year = 2024 AND ra.round = 1
AND    d.code IN ('ALO', 'HAM', 'VER', 'SAR', 'PIA')
ORDER  BY age_at_race DESC;


-- [6] 윈도 함수: driver_standings.points 는 "레이스 종료 후 시즌 누적 포인트"
--     results.points 를 SUM() OVER 로 누적하면 같은 값이 나옴 (Verstappen, 2024 1~4라운드)
SELECT ra.round,
       ra.name,
       r.position_order,
       r.points                                AS race_points,
       SUM(r.points) OVER (ORDER BY ra.round)  AS cumulative_points,
       ds.points                               AS standings_points,
       ds.position                             AS standings_rank
FROM   results r
JOIN   races ra           ON ra.race_id  = r.race_id
JOIN   driver_standings ds ON ds.race_id = r.race_id AND ds.driver_id = r.driver_id
WHERE  ra.year = 2024 AND r.driver_id = 830
AND    ra.round <= 4                         -- 5라운드부터 스프린트 포인트가 섞여 달라짐
ORDER  BY ra.round;
