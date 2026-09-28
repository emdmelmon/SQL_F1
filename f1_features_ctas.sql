/* ============================================================
   F1 최종 순위 예측 — 피처 테이블 (CTAS + ALTER TABLE)
   선행 조건: f1_schema_ddl_1.sql 실행 + CSV 8개 적재 완료

   RACE_DRIVER_FEATURES : (레이스, 드라이버) 1행 = 회귀 모델 입력 1건
     - 대상 기간: 2010년 이후 (현행 포인트 제도, 예선 데이터 완비)
     - y (타깃): position_order
     - 모든 피처는 "레이스 시작 전에 알 수 있는 값"만 사용 (데이터 누수 방지)
         · standings 테이블은 해당 레이스 "종료 후" 누적값 → 직전 라운드 값을 사용
         · 이번 레이스의 points, laps, time, fastest_lap, rank, status 는 사용 금지

   실행 방법: 파일 전체를 F5(스크립트 실행)로 한 번에 실행.
   다시 만들 때: 아래 DROP 주석을 풀고 실행.
   ============================================================ */

-- DROP TABLE race_driver_features CASCADE CONSTRAINTS PURGE;


/* ---------- 1. CTAS: 8개 테이블 JOIN → 피처 테이블 생성 ---------- */

CREATE TABLE race_driver_features AS
WITH
-- (1) 전체 기간 결과 + 드라이버별 과거 기록 (윈도 함수, 현재 레이스는 제외)
hist AS (
    SELECT r.race_id, r.driver_id, r.constructor_id,
           r.grid, r.position_order,
           ra.year, ra.round, ra.circuit_id, ra.race_date,
           COUNT(*) OVER (PARTITION BY r.race_id) AS n_starters,
           COUNT(*) OVER (PARTITION BY r.driver_id
                          ORDER BY ra.year, ra.round, r.result_id
                          ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS n_prev_races,
           AVG(r.position_order) OVER (PARTITION BY r.driver_id
                          ORDER BY ra.year, ra.round, r.result_id
                          ROWS BETWEEN 5 PRECEDING AND 1 PRECEDING) AS avg_finish_last5,
           AVG(CASE WHEN r.position IS NULL THEN 1 ELSE 0 END)          -- position NULL = 미완주
               OVER (PARTITION BY r.driver_id
                     ORDER BY ra.year, ra.round, r.result_id
                     ROWS BETWEEN 5 PRECEDING AND 1 PRECEDING) AS dnf_rate_last5,
           AVG(r.position_order) OVER (PARTITION BY r.driver_id, ra.circuit_id
                          ORDER BY ra.year, ra.round, r.result_id
                          ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS circuit_avg_finish
    FROM results r
    JOIN races   ra ON ra.race_id = r.race_id
),
-- (2) 예선 기록: 'm:ss.xxx' 문자열 → 초
quali_sec AS (
    SELECT race_id, driver_id, position AS quali_position,
           TO_NUMBER(SUBSTR(q1, 1, INSTR(q1, ':') - 1) DEFAULT NULL ON CONVERSION ERROR) * 60
         + TO_NUMBER(SUBSTR(q1, INSTR(q1, ':') + 1)    DEFAULT NULL ON CONVERSION ERROR) AS t1,
           TO_NUMBER(SUBSTR(q2, 1, INSTR(q2, ':') - 1) DEFAULT NULL ON CONVERSION ERROR) * 60
         + TO_NUMBER(SUBSTR(q2, INSTR(q2, ':') + 1)    DEFAULT NULL ON CONVERSION ERROR) AS t2,
           TO_NUMBER(SUBSTR(q3, 1, INSTR(q3, ':') - 1) DEFAULT NULL ON CONVERSION ERROR) * 60
         + TO_NUMBER(SUBSTR(q3, INSTR(q3, ':') + 1)    DEFAULT NULL ON CONVERSION ERROR) AS t3
    FROM qualifying
),
-- (3) 드라이버별 예선 최고 기록과 폴 포지션 대비 차이(%)
quali AS (
    SELECT race_id, driver_id, quali_position, best_sec,
           (best_sec / MIN(best_sec) OVER (PARTITION BY race_id) - 1) * 100 AS gap_pct
    FROM (SELECT race_id, driver_id, quali_position,
                 LEAST(COALESCE(t1, t2, t3), COALESCE(t2, t1, t3), COALESCE(t3, t1, t2)) AS best_sec
          FROM quali_sec)
),
-- (4) 직전 라운드 (같은 시즌 round - 1). 1라운드는 NULL
prev_race AS (
    SELECT ra.race_id, p.race_id AS prev_race_id
    FROM races ra
    LEFT JOIN races p ON p.year = ra.year AND p.round = ra.round - 1
)
SELECT h.race_id,
       h.driver_id,
       h.constructor_id,
       h.year,
       h.round,
       h.circuit_id,
       -- 출발 위치: 0(피트레인 출발) / NULL(2025 일부 결측)은 예선 순위 또는 최후미로 보정
       CASE WHEN h.grid > 0 THEN h.grid
            WHEN h.grid IS NULL AND q.quali_position IS NOT NULL THEN q.quali_position
            ELSE h.n_starters END                                    AS grid_pos,
       CASE WHEN h.grid = 0 THEN 1 ELSE 0 END                        AS pit_lane_start,
       q.quali_position,
       CASE WHEN q.gap_pct <= 20 THEN ROUND(q.gap_pct, 3) END        AS quali_gap_pct,  -- 20% 초과는 이상치 → NULL
       NVL(ds.points, 0)                                             AS prev_driver_points,
       ds.position                                                   AS prev_driver_rank,
       NVL(ds.wins, 0)                                               AS prev_driver_wins,
       NVL(cs.points, 0)                                             AS prev_constr_points,
       cs.position                                                   AS prev_constr_rank,
       ROUND(h.avg_finish_last5, 2)                                  AS avg_finish_last5,
       ROUND(h.dnf_rate_last5, 2)                                    AS dnf_rate_last5,
       ROUND(h.circuit_avg_finish, 2)                                AS circuit_avg_finish,
       h.n_prev_races,
       ROUND(MONTHS_BETWEEN(h.race_date, d.dob) / 12, 1)             AS driver_age,
       c.alt                                                         AS circuit_alt,
       h.n_starters,
       h.position_order                                              -- y (타깃)
FROM hist h
JOIN drivers   d  ON d.driver_id  = h.driver_id
JOIN circuits  c  ON c.circuit_id = h.circuit_id
JOIN prev_race pr ON pr.race_id   = h.race_id
LEFT JOIN quali q                  ON q.race_id  = h.race_id       AND q.driver_id = h.driver_id
LEFT JOIN driver_standings ds      ON ds.race_id = pr.prev_race_id AND ds.driver_id = h.driver_id
LEFT JOIN constructor_standings cs ON cs.race_id = pr.prev_race_id AND cs.constructor_id = h.constructor_id
WHERE h.year >= 2010;


/* ---------- 2. ALTER TABLE: CTAS는 제약조건을 복사하지 않으므로 직접 추가 ---------- */

-- 학습/평가 구분 컬럼 추가
ALTER TABLE race_driver_features ADD (data_split VARCHAR2(5));

UPDATE race_driver_features
SET    data_split = CASE WHEN year <= 2023 THEN 'TRAIN' ELSE 'TEST' END;
COMMIT;

-- (race_id, driver_id, position_order 등 원본의 NOT NULL은 CTAS가 그대로 가져옴)
ALTER TABLE race_driver_features MODIFY (
    data_split     NOT NULL,
    grid_pos       NOT NULL
);

ALTER TABLE race_driver_features ADD (
    CONSTRAINT pk_rdf PRIMARY KEY (race_id, driver_id),
    CONSTRAINT fk_rdf_race        FOREIGN KEY (race_id)        REFERENCES races (race_id),
    CONSTRAINT fk_rdf_driver      FOREIGN KEY (driver_id)      REFERENCES drivers (driver_id),
    CONSTRAINT fk_rdf_constructor FOREIGN KEY (constructor_id) REFERENCES constructors (constructor_id),
    CONSTRAINT ck_rdf_split       CHECK (data_split IN ('TRAIN', 'TEST')),
    CONSTRAINT ck_rdf_grid        CHECK (grid_pos >= 1),
    CONSTRAINT ck_rdf_pitlane     CHECK (pit_lane_start IN (0, 1))
);

COMMENT ON TABLE  race_driver_features IS '회귀 모델 입력: (레이스, 드라이버)별 레이스 시작 전 피처 + 최종 순위(y)';
COMMENT ON COLUMN race_driver_features.grid_pos           IS '출발 위치 (0/NULL 보정 완료)';
COMMENT ON COLUMN race_driver_features.quali_gap_pct      IS '예선 최고 기록의 폴 포지션 대비 차이(%)';
COMMENT ON COLUMN race_driver_features.prev_driver_points IS '직전 라운드까지 드라이버 누적 포인트';
COMMENT ON COLUMN race_driver_features.prev_constr_points IS '직전 라운드까지 컨스트럭터 누적 포인트';
COMMENT ON COLUMN race_driver_features.avg_finish_last5   IS '최근 5경기 평균 최종 순위';
COMMENT ON COLUMN race_driver_features.dnf_rate_last5     IS '최근 5경기 미완주 비율';
COMMENT ON COLUMN race_driver_features.circuit_avg_finish IS '해당 서킷 과거 평균 최종 순위';
COMMENT ON COLUMN race_driver_features.position_order     IS 'y: 최종 순위';
COMMENT ON COLUMN race_driver_features.data_split         IS 'TRAIN(2010~2023) / TEST(2024~)';

-- [제약조건 확인] P=PK, R=FK, C=CHECK/NOT NULL
SELECT constraint_name, constraint_type, search_condition
FROM   user_constraints
WHERE  table_name = 'RACE_DRIVER_FEATURES'
ORDER  BY constraint_type, constraint_name;

-- [코멘트 확인]
SELECT column_name, comments
FROM   user_col_comments
WHERE  table_name = 'RACE_DRIVER_FEATURES'
AND    comments IS NOT NULL;

-- [CHECK 동작 테스트] ORA-02290 오류가 나면 정상 (제약조건이 막은 것)
UPDATE race_driver_features SET data_split = 'VALID' WHERE ROWNUM = 1;
ROLLBACK;


/* ---------- 3. SELECT로 확인 ---------- */

-- [분할 확인 1] TRAIN / TEST 건수, 레이스 수, 기간, 비율
SELECT data_split,
       COUNT(*)                                         AS n_rows,
       COUNT(DISTINCT race_id)                          AS n_races,
       MIN(year)                                        AS from_year,
       MAX(year)                                        AS to_year,
       ROUND(RATIO_TO_REPORT(COUNT(*)) OVER () * 100, 1) AS pct
FROM   race_driver_features
GROUP  BY data_split
ORDER  BY from_year;

-- [분할 확인 2] 연도별로 어느 쪽에 들어갔는지
SELECT year, data_split, COUNT(*) AS n_rows, COUNT(DISTINCT race_id) AS n_races
FROM   race_driver_features
GROUP  BY year, data_split
ORDER  BY year;

-- [분할 확인 3] 규칙 위반 검사 — 0건이어야 정상
SELECT COUNT(*) AS wrong_split
FROM   race_driver_features
WHERE  (year <= 2023 AND data_split <> 'TRAIN')
   OR  (year >= 2024 AND data_split <> 'TEST');

-- [분할 확인 4] 한 레이스가 TRAIN/TEST 양쪽에 걸쳐 있는지 — 0건이어야 정상
SELECT race_id
FROM   race_driver_features
GROUP  BY race_id
HAVING COUNT(DISTINCT data_split) > 1;

-- 피처별 결측 건수
SELECT COUNT(*)                                      AS total,
       COUNT(*) - COUNT(quali_position)              AS null_quali_pos,
       COUNT(*) - COUNT(quali_gap_pct)               AS null_quali_gap,
       COUNT(*) - COUNT(prev_driver_rank)            AS null_prev_rank,
       COUNT(*) - COUNT(avg_finish_last5)            AS null_last5,
       COUNT(*) - COUNT(circuit_avg_finish)          AS null_circuit_avg
FROM   race_driver_features;

-- 피처와 y의 상관계수 (값이 클수록 순위 예측에 유용)
SELECT ROUND(CORR(grid_pos,           position_order), 3) AS r_grid,
       ROUND(CORR(quali_gap_pct,      position_order), 3) AS r_quali_gap,
       ROUND(CORR(prev_driver_points, position_order), 3) AS r_drv_pts,
       ROUND(CORR(prev_constr_points, position_order), 3) AS r_con_pts,
       ROUND(CORR(avg_finish_last5,   position_order), 3) AS r_last5,
       ROUND(CORR(dnf_rate_last5,     position_order), 3) AS r_dnf,
       ROUND(CORR(circuit_avg_finish, position_order), 3) AS r_circuit
FROM   race_driver_features
WHERE  data_split = 'TRAIN';

-- 샘플: 2024 시즌 1라운드
SELECT f.grid_pos, d.code, f.quali_gap_pct, f.prev_driver_points,
       f.avg_finish_last5, f.position_order
FROM   race_driver_features f
JOIN   drivers d ON d.driver_id = f.driver_id
WHERE  f.year = 2024 AND f.round = 1
ORDER  BY f.grid_pos;
