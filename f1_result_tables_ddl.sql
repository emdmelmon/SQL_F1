/* ============================================================
   F1 최종 순위 예측 — 테스트 데이터 분석 결과 저장 테이블 (설계)
   선행 조건: f1_features_ctas.sql 실행 완료 (race_driver_features 존재)

   MODEL_RUNS           : 모델 1회 실행 = 1행 (모델 정보 + 평가 지표)
     ├─ MODEL_COEFFICIENTS : 모델별 회귀 계수
     └─ PREDICTIONS        : 모델별 (레이스, 드라이버) 예측 순위
                              └─ FK → RACE_DRIVER_FEATURES

   1단계에서는 테이블 구조만 생성 (빈 테이블).
   모델 학습 · 예측 결과 INSERT는 2단계에서 f1_baseline_model.sql 로 실행.

   실행 방법: 파일 전체를 F5(스크립트 실행)로 한 번에 실행.
   ============================================================ */


/* ---------- 1. 테이블 생성 ---------- */

CREATE SEQUENCE seq_model_id START WITH 1 INCREMENT BY 1 NOCACHE;

CREATE TABLE model_runs (
    model_id      NUMBER(5)      NOT NULL,
    model_name    VARCHAR2(50)   NOT NULL,
    model_type    VARCHAR2(30)   NOT NULL,     -- SQL_REGR / LINEAR / RANDOM_FOREST ...
    feature_list  VARCHAR2(500)  NOT NULL,
    train_years   VARCHAR2(20),
    test_years    VARCHAR2(20),
    n_train       NUMBER(6),
    n_test        NUMBER(6),
    mae           NUMBER(6,3),                 -- 순위 평균 절대 오차
    rmse          NUMBER(6,3),
    spearman      NUMBER(5,4),                 -- 레이스별 순위 상관계수 평균
    winner_acc    NUMBER(5,4),                 -- 우승자 적중률
    podium_hit    NUMBER(5,4),                 -- 포디움(1~3위) 적중률
    run_date      DATE           DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_model_runs PRIMARY KEY (model_id),
    CONSTRAINT uq_model_runs_name UNIQUE (model_name)
);

CREATE TABLE model_coefficients (
    model_id      NUMBER(5)      NOT NULL,
    feature_name  VARCHAR2(30)   NOT NULL,     -- 'INTERCEPT' 포함
    coefficient   NUMBER(12,6)   NOT NULL,
    CONSTRAINT pk_model_coef PRIMARY KEY (model_id, feature_name),
    CONSTRAINT fk_coef_model FOREIGN KEY (model_id)
        REFERENCES model_runs (model_id) ON DELETE CASCADE
);

CREATE TABLE predictions (
    model_id         NUMBER(5)    NOT NULL,
    race_id          NUMBER(5)    NOT NULL,
    driver_id        NUMBER(5)    NOT NULL,
    predicted_score  NUMBER(8,4)  NOT NULL,    -- 회귀 예측값 (작을수록 상위)
    predicted_rank   NUMBER(3)    NOT NULL,    -- 레이스 내 예측값 정렬 순위
    actual_position  NUMBER(3)    NOT NULL,    -- 실제 position_order
    rank_error       NUMBER(3)    GENERATED ALWAYS AS (ABS(predicted_rank - actual_position)) VIRTUAL,
    CONSTRAINT pk_predictions PRIMARY KEY (model_id, race_id, driver_id),
    CONSTRAINT fk_pred_model FOREIGN KEY (model_id)
        REFERENCES model_runs (model_id) ON DELETE CASCADE,
    CONSTRAINT fk_pred_feature FOREIGN KEY (race_id, driver_id)
        REFERENCES race_driver_features (race_id, driver_id)
);


/* ---------- 2. SELECT로 확인 (1단계: 빈 테이블 구조만 확인) ---------- */

-- 생성된 결과 테이블 / 시퀀스
SELECT table_name FROM user_tables
WHERE  table_name IN ('MODEL_RUNS', 'MODEL_COEFFICIENTS', 'PREDICTIONS');

SELECT sequence_name, last_number FROM user_sequences;

-- 제약조건 (P=PK, R=FK, U=UNIQUE, C=CHECK/NOT NULL)
SELECT table_name, constraint_name, constraint_type, r_constraint_name
FROM   user_constraints
WHERE  table_name IN ('MODEL_RUNS', 'MODEL_COEFFICIENTS', 'PREDICTIONS')
AND    constraint_type IN ('P', 'R', 'U')
ORDER  BY table_name, constraint_type;

-- 컬럼 구조
SELECT table_name, column_name, data_type, data_length, data_precision, data_scale, nullable
FROM   user_tab_columns
WHERE  table_name IN ('MODEL_RUNS', 'MODEL_COEFFICIENTS', 'PREDICTIONS')
ORDER  BY table_name, column_id;
