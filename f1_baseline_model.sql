/* ============================================================
   F1 최종 순위 예측 — 기준(Baseline) 모델 (2단계 분석용)
   선행 조건: f1_features_ctas.sql → f1_result_tables_ddl.sql 실행 완료

   SQL만으로 만든 기준 모델(출발 위치 1개 피처 선형회귀)을 학습하고
   TEST 데이터 예측 결과를 MODEL_RUNS / MODEL_COEFFICIENTS / PREDICTIONS 에
   INSERT INTO ... 로 저장함. Python(sklearn) 모델도 같은 테이블에 INSERT 하면 됨.

   실행 방법: 파일 전체를 F5(스크립트 실행)로 한 번에 실행.
   다시 실행할 때: 아래 DELETE 주석을 풀고 실행 (CASCADE로 계수·예측도 함께 삭제)
   ============================================================ */

-- DELETE FROM model_runs WHERE model_name = 'BASELINE_GRID_SQL';


/* ---------- 1. 기준 모델: y = a + b * grid_pos (TRAIN 데이터로 SQL 회귀) ---------- */

-- 모델 등록
INSERT INTO model_runs (model_id, model_name, model_type, feature_list, train_years, test_years)
VALUES (seq_model_id.NEXTVAL, 'BASELINE_GRID_SQL', 'SQL_REGR', 'grid_pos', '2010-2023', '2024-');

-- 회귀 계수 저장 (REGR_INTERCEPT / REGR_SLOPE)
INSERT INTO model_coefficients (model_id, feature_name, coefficient)
SELECT m.model_id, 'INTERCEPT', ROUND(REGR_INTERCEPT(f.position_order, f.grid_pos), 6)
FROM   model_runs m, race_driver_features f
WHERE  m.model_name = 'BASELINE_GRID_SQL' AND f.data_split = 'TRAIN'
GROUP  BY m.model_id;

INSERT INTO model_coefficients (model_id, feature_name, coefficient)
SELECT m.model_id, 'grid_pos', ROUND(REGR_SLOPE(f.position_order, f.grid_pos), 6)
FROM   model_runs m, race_driver_features f
WHERE  m.model_name = 'BASELINE_GRID_SQL' AND f.data_split = 'TRAIN'
GROUP  BY m.model_id;

-- TEST 데이터 예측 → 레이스별 정렬(ROW_NUMBER)로 최종 순위 산출
INSERT INTO predictions (model_id, race_id, driver_id, predicted_score, predicted_rank, actual_position)
SELECT m.model_id, f.race_id, f.driver_id,
       ROUND(a.coefficient + b.coefficient * f.grid_pos, 4),
       ROW_NUMBER() OVER (PARTITION BY f.race_id
                          ORDER BY a.coefficient + b.coefficient * f.grid_pos, f.quali_position),
       f.position_order
FROM   race_driver_features f
JOIN   model_runs m         ON m.model_name = 'BASELINE_GRID_SQL'
JOIN   model_coefficients a ON a.model_id = m.model_id AND a.feature_name = 'INTERCEPT'
JOIN   model_coefficients b ON b.model_id = m.model_id AND b.feature_name = 'grid_pos'
WHERE  f.data_split = 'TEST';

-- 평가 지표 계산 후 MODEL_RUNS 갱신
UPDATE model_runs m
SET n_train = (SELECT COUNT(*) FROM race_driver_features WHERE data_split = 'TRAIN'),
    (n_test, mae, rmse, winner_acc, podium_hit) = (
        SELECT COUNT(*),
               ROUND(AVG(p.rank_error), 3),
               ROUND(SQRT(AVG(POWER(p.rank_error, 2))), 3),
               ROUND(SUM(CASE WHEN p.predicted_rank = 1 AND p.actual_position = 1 THEN 1 ELSE 0 END)
                     / COUNT(DISTINCT p.race_id), 4),
               ROUND(SUM(CASE WHEN p.predicted_rank <= 3 AND p.actual_position <= 3 THEN 1 ELSE 0 END)
                     / (3 * COUNT(DISTINCT p.race_id)), 4)
        FROM   predictions p
        WHERE  p.model_id = m.model_id),
    spearman = (
        SELECT ROUND(AVG(rho), 4)
        FROM  (SELECT CORR(p.predicted_rank, p.actual_position) AS rho
               FROM   predictions p
               WHERE  p.model_id = m.model_id
               GROUP  BY p.race_id))
WHERE m.model_name = 'BASELINE_GRID_SQL';

COMMIT;


/* ---------- 2. SELECT로 확인 ---------- */

-- 모델 성능 비교표 (Python 모델을 추가하면 여기서 함께 비교됨)
SELECT model_id, model_name, feature_list, n_train, n_test,
       mae, rmse, spearman, winner_acc, podium_hit
FROM   model_runs
ORDER  BY model_id;

-- 회귀식
SELECT m.model_name, c.feature_name, c.coefficient
FROM   model_coefficients c
JOIN   model_runs m ON m.model_id = c.model_id
ORDER  BY m.model_id, c.feature_name;

-- 최근 레이스 예측 순위 vs 실제 순위
SELECT ra.year, ra.name AS race, p.predicted_rank, d.code,
       d.forename || ' ' || d.surname AS driver,
       p.actual_position, p.rank_error
FROM   predictions p
JOIN   model_runs m ON m.model_id  = p.model_id
JOIN   races ra     ON ra.race_id  = p.race_id
JOIN   drivers d    ON d.driver_id = p.driver_id
WHERE  m.model_name = 'BASELINE_GRID_SQL'
AND    p.race_id = (SELECT MAX(race_id) FROM predictions)
ORDER  BY p.predicted_rank;
