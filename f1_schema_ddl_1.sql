/* ============================================================
   F1 최종 순위 예측 — 스키마 DDL (Oracle SQL Developer)
   사용 테이블 8개:
     RESULTS
       ├─ RACES
       │    └─ CIRCUITS
       ├─ DRIVERS
       ├─ CONSTRUCTORS
       ├─ QUALIFYING
       ├─ DRIVER_STANDINGS
       └─ CONSTRUCTOR_STANDINGS

   실행 방법: 파일 전체를 F5(스크립트 실행)로 한 번에 실행.
   팀원 전원이 이 파일을 그대로 실행하면 같은 스키마가 생김.

   생성 순서 (FK 의존성):
     1단계 — 참조만 되는 테이블: circuits, drivers, constructors
     2단계 — circuits 참조: races
     3단계 — races / drivers / constructors 참조:
             results, qualifying, driver_standings, constructor_standings

   컬럼은 원본 CSV와 같은 순서 · 같은 개수. 이름만 이렇게 바뀜:
     - camelCase → snake_case  (raceId → race_id, positionOrder → position_order ...)
     - races.date → race_date, races.time → race_time   (DATE는 Oracle 예약어)
     - number → car_number  (drivers, results, qualifying / NUMBER는 Oracle 예약어)
   → Import Data 마법사에서 컬럼 매칭을 "위치(Position)" 기준으로 하면 됨.

   참고: status 테이블은 쓰지 않으므로 results.status_id 는
         FK 없이 일반 NUMBER 컬럼으로 둠.
   ============================================================ */


/* ---------- 1단계: 의존성 없는 테이블 ---------- */

CREATE TABLE circuits (
    circuit_id    NUMBER(4)      NOT NULL,
    circuit_ref   VARCHAR2(50)   NOT NULL,
    name          VARCHAR2(100)  NOT NULL,
    location      VARCHAR2(100),
    country       VARCHAR2(50),
    lat           NUMBER(9,5),
    lng           NUMBER(9,5),
    alt           NUMBER(6),
    url           VARCHAR2(200),
    CONSTRAINT pk_circuits PRIMARY KEY (circuit_id),
    CONSTRAINT uq_circuits_ref UNIQUE (circuit_ref)
);

CREATE TABLE drivers (
    driver_id     NUMBER(5)      NOT NULL,
    driver_ref    VARCHAR2(50)   NOT NULL,
    car_number    NUMBER(3),        -- CSV: number (NUMBER는 Oracle 예약어라 이름 변경)
    code          VARCHAR2(10),
    forename      VARCHAR2(50)   NOT NULL,
    surname       VARCHAR2(50)   NOT NULL,
    dob           DATE,
    nationality   VARCHAR2(50),
    url           VARCHAR2(200),
    CONSTRAINT pk_drivers PRIMARY KEY (driver_id),
    CONSTRAINT uq_drivers_ref UNIQUE (driver_ref)
);

CREATE TABLE constructors (
    constructor_id   NUMBER(4)      NOT NULL,
    constructor_ref  VARCHAR2(50)   NOT NULL,
    name             VARCHAR2(100)  NOT NULL,
    nationality      VARCHAR2(50),
    url              VARCHAR2(200),
    CONSTRAINT pk_constructors PRIMARY KEY (constructor_id),
    CONSTRAINT uq_constructors_ref UNIQUE (constructor_ref)
);


/* ---------- 2단계: races (circuits 참조) ---------- */

CREATE TABLE races (
    race_id       NUMBER(5)      NOT NULL,
    year          NUMBER(4)      NOT NULL,
    round         NUMBER(2)      NOT NULL,
    circuit_id    NUMBER(4)      NOT NULL,
    name          VARCHAR2(100)  NOT NULL,
    race_date     DATE,
    race_time     VARCHAR2(8),
    url           VARCHAR2(200),
    fp1_date      DATE,  fp1_time    VARCHAR2(8),
    fp2_date      DATE,  fp2_time    VARCHAR2(8),
    fp3_date      DATE,  fp3_time    VARCHAR2(8),
    quali_date    DATE,  quali_time  VARCHAR2(8),
    sprint_date   DATE,  sprint_time VARCHAR2(8),
    CONSTRAINT pk_races PRIMARY KEY (race_id),
    CONSTRAINT uq_races_year_round UNIQUE (year, round),
    CONSTRAINT fk_races_circuit FOREIGN KEY (circuit_id)
        REFERENCES circuits (circuit_id)
);


/* ---------- 3단계: races / drivers / constructors 참조 ---------- */

CREATE TABLE results (
    result_id         NUMBER(6)      NOT NULL,
    race_id           NUMBER(5)      NOT NULL,
    driver_id         NUMBER(5)      NOT NULL,
    constructor_id    NUMBER(4)      NOT NULL,
    car_number        NUMBER(3),        -- CSV: number (NUMBER는 Oracle 예약어라 이름 변경)
    grid              NUMBER(3),                  -- 2025년 일부 NULL 존재
    position          NUMBER(3),
    position_text     VARCHAR2(4),
    position_order    NUMBER(3)      NOT NULL,
    points            NUMBER(5,2)    DEFAULT 0 NOT NULL,   -- 1.33, 4.14 같은 값 존재
    laps              NUMBER(4)      DEFAULT 0,
    time              VARCHAR2(20),
    milliseconds      NUMBER(10),
    fastest_lap       NUMBER(3),
    rank              NUMBER(3),
    fastest_lap_time  VARCHAR2(10),
    fastest_lap_speed NUMBER(7,3),
    status_id         NUMBER(3)      NOT NULL,   -- status 테이블 미사용: FK 없음
    CONSTRAINT pk_results PRIMARY KEY (result_id),
    CONSTRAINT fk_results_race        FOREIGN KEY (race_id)        REFERENCES races (race_id),
    CONSTRAINT fk_results_driver      FOREIGN KEY (driver_id)      REFERENCES drivers (driver_id),
    CONSTRAINT fk_results_constructor FOREIGN KEY (constructor_id) REFERENCES constructors (constructor_id)
    -- (race_id, driver_id) UNIQUE는 걸지 않음:
    -- 1950~1978년에 한 드라이버가 한 레이스에서 차 두 대를 탄 기록이 있어 중복됨
);

CREATE TABLE qualifying (
    qualify_id      NUMBER(6)     NOT NULL,
    race_id         NUMBER(5)     NOT NULL,
    driver_id       NUMBER(5)     NOT NULL,
    constructor_id  NUMBER(4)     NOT NULL,
    car_number      NUMBER(3),        -- CSV: number (NUMBER는 Oracle 예약어라 이름 변경)
    position        NUMBER(3),
    q1              VARCHAR2(10),
    q2              VARCHAR2(10),
    q3              VARCHAR2(10),
    CONSTRAINT pk_qualifying PRIMARY KEY (qualify_id),
    CONSTRAINT fk_quali_race        FOREIGN KEY (race_id)        REFERENCES races (race_id),
    CONSTRAINT fk_quali_driver      FOREIGN KEY (driver_id)      REFERENCES drivers (driver_id),
    CONSTRAINT fk_quali_constructor FOREIGN KEY (constructor_id) REFERENCES constructors (constructor_id),
    CONSTRAINT uq_quali_race_driver UNIQUE (race_id, driver_id)
);

CREATE TABLE driver_standings (
    driver_standings_id  NUMBER(7)    NOT NULL,
    race_id              NUMBER(5)    NOT NULL,
    driver_id            NUMBER(5)    NOT NULL,
    points               NUMBER(7,2)  DEFAULT 0 NOT NULL,
    position             NUMBER(4),
    position_text        VARCHAR2(4),
    wins                 NUMBER(3)    DEFAULT 0,
    CONSTRAINT pk_driver_standings PRIMARY KEY (driver_standings_id),
    CONSTRAINT fk_dstand_race   FOREIGN KEY (race_id)   REFERENCES races (race_id),
    CONSTRAINT fk_dstand_driver FOREIGN KEY (driver_id) REFERENCES drivers (driver_id),
    CONSTRAINT uq_dstand_race_driver UNIQUE (race_id, driver_id)
);

CREATE TABLE constructor_standings (
    constructor_standings_id  NUMBER(7)    NOT NULL,
    race_id                   NUMBER(5)    NOT NULL,
    constructor_id            NUMBER(4)    NOT NULL,
    points                    NUMBER(7,2)  DEFAULT 0 NOT NULL,
    position                  NUMBER(4),
    position_text             VARCHAR2(4),
    wins                      NUMBER(3)    DEFAULT 0,
    CONSTRAINT pk_constructor_standings PRIMARY KEY (constructor_standings_id),
    CONSTRAINT fk_cstand_race        FOREIGN KEY (race_id)        REFERENCES races (race_id),
    CONSTRAINT fk_cstand_constructor FOREIGN KEY (constructor_id) REFERENCES constructors (constructor_id),
    CONSTRAINT uq_cstand_race_constructor UNIQUE (race_id, constructor_id)
);


/* ============================================================
   참고
   - CSV 적재 순서도 위와 같이:
       circuits, drivers, constructors → races →
       results, qualifying, driver_standings, constructor_standings
     (순서가 틀리면 FK 위반으로 적재 실패)
   - CSV의 "\N" 결측값은 Import Data 마법사에서 NULL로 매핑할 것.
   - 피처 테이블(race_driver_features)은 CSV 적재가 끝난 뒤
     f1_features_ctas.sql 을 따로 실행해서 만듦.
   ============================================================ */


/* ============================================================
   4. 컬럼 설명 (COMMENT ON)
   CSV 값 대부분이 1, 2 같은 숫자(ID/코드)라서 각 컬럼의 의미를 DB에 기록.
   테이블이 이미 있어도 이 구간만 따로 실행 가능 (여러 번 실행해도 덮어쓰기만 됨).
   ============================================================ */

COMMENT ON TABLE  circuits              IS '서킷(경기장) 정보';
COMMENT ON COLUMN circuits.circuit_ref  IS '서킷 고유 문자 키 (예: monaco)';
COMMENT ON COLUMN circuits.alt          IS '해발 고도(m)';

COMMENT ON TABLE  drivers               IS '드라이버 정보';
COMMENT ON COLUMN drivers.car_number    IS '드라이버 고정 차량 번호 (2014년 이후 도입, 이전은 NULL)';
COMMENT ON COLUMN drivers.code          IS '3글자 약칭 (예: HAM, VER)';
COMMENT ON COLUMN drivers.dob           IS '생년월일';

COMMENT ON TABLE  constructors          IS '컨스트럭터(팀) 정보';

COMMENT ON TABLE  races                 IS '레이스(그랑프리) 일정';
COMMENT ON COLUMN races.round           IS '시즌 내 라운드 번호 (1 = 개막전)';
COMMENT ON COLUMN races.race_time       IS '결승 시작 시각 (UTC)';

COMMENT ON TABLE  results               IS '레이스 결과: 1행 = 한 레이스에서 한 드라이버의 결과';
COMMENT ON COLUMN results.grid          IS '출발 위치 (0 = 피트레인 출발)';
COMMENT ON COLUMN results.position      IS '공식 완주 순위 (미완주·실격 등은 NULL)';
COMMENT ON COLUMN results.position_text IS '순위 표기: 숫자 또는 R=리타이어, D=실격, E=제외, W=기권, F=예선 탈락, N=순위 미분류';
COMMENT ON COLUMN results.position_order IS '최종 정렬 순위 (미완주 포함 1~N, 예측 대상 y)';
COMMENT ON COLUMN results.points        IS '획득 포인트';
COMMENT ON COLUMN results.laps          IS '완료한 랩 수';
COMMENT ON COLUMN results.time          IS '완주 기록 (1위는 총 시간, 나머지는 1위와의 차이)';
COMMENT ON COLUMN results.milliseconds  IS '완주 기록 (밀리초)';
COMMENT ON COLUMN results.fastest_lap   IS '개인 최고 랩타임을 기록한 랩 번호';
COMMENT ON COLUMN results.rank          IS '해당 레이스 내 최고 랩타임 순위';
COMMENT ON COLUMN results.fastest_lap_time  IS '개인 최고 랩타임 (m:ss.xxx)';
COMMENT ON COLUMN results.fastest_lap_speed IS '최고 랩 평균 속도 (km/h)';
COMMENT ON COLUMN results.status_id     IS '완주 상태 코드 (1 = 완주, 그 외 = 사고·고장·랩 다운 등)';

COMMENT ON TABLE  qualifying            IS '예선 결과';
COMMENT ON COLUMN qualifying.position   IS '예선 순위';
COMMENT ON COLUMN qualifying.q1         IS 'Q1 랩타임 (m:ss.xxx)';
COMMENT ON COLUMN qualifying.q2         IS 'Q2 랩타임 (Q1 통과자만)';
COMMENT ON COLUMN qualifying.q3         IS 'Q3 랩타임 (Q2 통과자만, 상위 10명)';

COMMENT ON TABLE  driver_standings      IS '드라이버 챔피언십 순위: 해당 레이스 종료 후 누적값';
COMMENT ON COLUMN driver_standings.points   IS '시즌 누적 포인트';
COMMENT ON COLUMN driver_standings.position IS '시즌 순위';
COMMENT ON COLUMN driver_standings.wins     IS '시즌 누적 우승 횟수';

COMMENT ON TABLE  constructor_standings IS '컨스트럭터 챔피언십 순위: 해당 레이스 종료 후 누적값';
COMMENT ON COLUMN constructor_standings.points   IS '시즌 누적 포인트';
COMMENT ON COLUMN constructor_standings.position IS '시즌 순위';
COMMENT ON COLUMN constructor_standings.wins     IS '시즌 누적 우승 횟수';


/* ============================================================
   5. CSV Import 후 SELECT로 확인
   ============================================================ */

-- [확인 1] 테이블별 건수 (CSV 행 수와 같아야 함)
--   78 / 865 / 214 / 1172 / 27546 / 11276 / 35672 / 13785
SELECT 'circuits' AS table_name, COUNT(*) AS n_rows FROM circuits UNION ALL
SELECT 'drivers',               COUNT(*) FROM drivers               UNION ALL
SELECT 'constructors',          COUNT(*) FROM constructors          UNION ALL
SELECT 'races',                 COUNT(*) FROM races                 UNION ALL
SELECT 'results',               COUNT(*) FROM results               UNION ALL
SELECT 'qualifying',            COUNT(*) FROM qualifying            UNION ALL
SELECT 'driver_standings',      COUNT(*) FROM driver_standings      UNION ALL
SELECT 'constructor_standings', COUNT(*) FROM constructor_standings;

-- [확인 2] 원본 숫자 ID → JOIN으로 이름 풀어보기 (2024 시즌 1라운드)
SELECT r.race_id, r.driver_id, r.constructor_id,             -- CSV 원본 값 (숫자)
       ra.name AS race, c.name AS circuit,                  -- JOIN으로 얻은 의미
       r.grid, r.position_order, r.position_text,
       d.forename || ' ' || d.surname AS driver, co.name AS team, r.points
FROM   results r
JOIN   races ra        ON ra.race_id        = r.race_id
JOIN   circuits c      ON c.circuit_id      = ra.circuit_id
JOIN   drivers d       ON d.driver_id       = r.driver_id
JOIN   constructors co ON co.constructor_id = r.constructor_id
WHERE  ra.year = 2024 AND ra.round = 1
ORDER  BY r.position_order;

-- [확인 3] position_text 코드별 건수
SELECT position_text, COUNT(*) AS n_rows
FROM   results
WHERE  REGEXP_LIKE(position_text, '[^0-9]')
GROUP  BY position_text
ORDER  BY n_rows DESC;

-- [확인 4] 컬럼 설명 조회 (테이블 명세서 작성용)
SELECT table_name, column_name, comments
FROM   user_col_comments
WHERE  table_name IN ('CIRCUITS', 'DRIVERS', 'CONSTRUCTORS', 'RACES', 'RESULTS',
                      'QUALIFYING', 'DRIVER_STANDINGS', 'CONSTRUCTOR_STANDINGS')
AND    comments IS NOT NULL
ORDER  BY table_name, column_name;
