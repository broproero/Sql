/* =====================================================================
   Практическая работа №4 - Вариант 25 - Информационная система больницы
   Тема: создание, изменение и удаление таблиц на Transact-SQL,
         ограничения (PRIMARY KEY, FOREIGN KEY, NOT NULL, UNIQUE, CHECK, DEFAULT)

   В методичке задание дано для базы "Университет":
        STUDENT (студент)       ->  здесь PATIENT (пациент)
        TEACHER (преподаватель) ->  здесь DOCTOR  (врач)
        KAFEDRA (кафедра)       ->  здесь Отделения (отделение больницы)
   Запускать целиком (F5) в SSMS. Скрипт можно запускать повторно.
   ===================================================================== */

-- 0. Подготовка: база данных и таблица Отделения (из лаб. 2-3)
-- Если базы HospitalDB на этом сервере нет - создаём её (иначе ошибка
-- "Database 'HospitalDB' does not exist")
IF DB_ID(N'HospitalDB') IS NULL
    CREATE DATABASE HospitalDB;
GO
USE HospitalDB;
GO

-- Если таблицы Отделения ещё нет - создаём
IF OBJECT_ID(N'dbo.Отделения', N'U') IS NULL
    CREATE TABLE Отделения (
        Код_отделения   INT PRIMARY KEY IDENTITY(1,1),
        Название        NVARCHAR(100) NOT NULL,
        Этаж            INT NOT NULL,
        Номера_комнат   NVARCHAR(100) NOT NULL,
        ФИО_заведующего NVARCHAR(150) NOT NULL
    );
GO

-- Удаляем старые версии таблиц (сначала зависимые) - скрипт можно запускать повторно
DROP TABLE IF EXISTS DOCTOR;
DROP TABLE IF EXISTS PATIENT;
GO

-- Добавляем только те отделения, которых ещё нет (чтобы внешним ключам было на что ссылаться)
INSERT INTO Отделения (Название, Этаж, Номера_комнат, ФИО_заведующего)
SELECT v.Название, v.Этаж, v.Номера_комнат, v.ФИО_заведующего
FROM (VALUES
    (N'Хирургия', 2, N'201-215', N'Ахметов Серик Болатович'),
    (N'Терапия', 1, N'101-120', N'Нурланова Гульнара Маратовна'),
    (N'Неврология', 3, N'301-310', N'Сейтказин Данияр Ержанович'),
    (N'Кардиология', 4, N'401-412', N'Омарова Айгуль Кайратовна'),
    (N'Педиатрия', 5, N'501-518', N'Жумабаев Ерлан Асхатович')
) AS v (Название, Этаж, Номера_комнат, ФИО_заведующего)
WHERE NOT EXISTS (SELECT 1 FROM Отделения o WHERE o.Название = v.Название);
GO

-- ЗАДАНИЕ 1. Таблица PATIENT (пациент) - аналог STUDENT
CREATE TABLE PATIENT (
    PATIENT_ID     INT IDENTITY(1,1) NOT NULL,   -- счётчик (автонумерация)
    PNAME          NVARCHAR(30)  NOT NULL,       -- имя пациента
    PFNAME         NVARCHAR(30)  NOT NULL,       -- фамилия пациента
    BILL           REAL          NULL,           -- стоимость лечения (аналог STIPEND)
    SEVERITY       INT           NULL,           -- степень тяжести 1..5 (аналог KURS)
    CITY           NVARCHAR(30)  NULL,           -- город
    BIRTHDAY       DATE          NULL,           -- день рождения
    [WARD]         NVARCHAR(10)  NULL,           -- палата (аналог GROUP)
    KOD_OTDELENIYA INT           NULL,           -- отделение (внешний ключ)
    CONSTRAINT PK_PATIENT PRIMARY KEY (PATIENT_ID),
    CONSTRAINT CK_PATIENT_BILL CHECK (BILL < 500000),
    CONSTRAINT CK_PATIENT_SEVERITY CHECK (SEVERITY BETWEEN 1 AND 5),
    CONSTRAINT FK_PATIENT_OTDELENIYA FOREIGN KEY (KOD_OTDELENIYA)
        REFERENCES Отделения (Код_отделения)
);
GO

-- ЗАДАНИЕ 2. Таблица DOCTOR (врач) - аналог TEACHER
CREATE TABLE DOCTOR (
    KOD_DOCTOR     INT IDENTITY(1,1) NOT NULL,   -- код врача
    KOD_OTDELENIYA INT           NOT NULL,       -- отделение, где работает (внешний ключ)
    NAME_DOCTOR    NVARCHAR(100) NOT NULL,       -- ФИО врача
    INDEF_KOD      NVARCHAR(10)  NOT NULL,       -- идентификационный код (уникальный)
    DOLGNOST       NVARCHAR(30)  NOT NULL
                   CONSTRAINT DF_DOCTOR_DOLGNOST DEFAULT N'интерн',
    ZVANIE         NVARCHAR(10)  NOT NULL
                   CONSTRAINT DF_DOCTOR_ZVANIE DEFAULT N'нет',
    SALARY         MONEY         NOT NULL
                   CONSTRAINT DF_DOCTOR_SALARY DEFAULT 150000,   -- ставка
    RISE           MONEY         NOT NULL
                   CONSTRAINT DF_DOCTOR_RISE DEFAULT 0,          -- надбавка
    DATA_HIRE      DATE          NOT NULL
                   CONSTRAINT DF_DOCTOR_HIRE DEFAULT GETDATE(),  -- дата приёма
    BIRTHDAY       DATE          NULL,
    POL            NCHAR(1)      NULL,
    TEL_DOCTOR     NVARCHAR(8)   NULL,
    CONSTRAINT PK_DOCTOR PRIMARY KEY (KOD_DOCTOR),
    CONSTRAINT UQ_DOCTOR_INDEF UNIQUE (INDEF_KOD),
    CONSTRAINT FK_DOCTOR_OTDELENIYA FOREIGN KEY (KOD_OTDELENIYA)
        REFERENCES Отделения (Код_отделения),
    CONSTRAINT CK_DOCTOR_DOLGNOST CHECK (DOLGNOST IN
        (N'заведующий', N'ведущий врач', N'врач', N'интерн')),
    CONSTRAINT CK_DOCTOR_ZVANIE CHECK (ZVANIE IN (N'к.м.н', N'д.м.н', N'нет')),
    CONSTRAINT CK_DOCTOR_SALARY CHECK (SALARY > 0),
    CONSTRAINT CK_DOCTOR_RISE CHECK (RISE >= 0),
    CONSTRAINT CK_DOCTOR_POL CHECK (POL IN (N'ж', N'Ж', N'м', N'М')),
    CONSTRAINT CK_DOCTOR_TEL CHECK (TEL_DOCTOR LIKE '[1-9][0-9]-[0-9][0-9]-[0-9][0-9]')
);
GO

-- ЗАПОЛНЕНИЕ ТАБЛИЦ ДАННЫМИ (минимум 5 строк в каждой)
-- Отделение указано названием, код берётся из таблицы Отделения через JOIN
INSERT INTO PATIENT (PNAME, PFNAME, BILL, SEVERITY, CITY, BIRTHDAY, [WARD], KOD_OTDELENIYA)
SELECT v.PNAME, v.PFNAME, v.BILL, v.SEVERITY, v.CITY, v.BIRTHDAY, v.WARD, o.Код_отделения
FROM (VALUES
    (N'Алексей', N'Иванов', 45000, 2, N'Алматы', '1981-03-14', N'П-12', N'Хирургия'),
    (N'Айжан', N'Смагулова', 12000, 1, N'Алматы', '1994-07-02', N'П-03', N'Терапия'),
    (N'Елена', N'Петрова', 98000.5, 4, N'Астана', '1968-11-21', N'П-21', N'Кардиология'),
    (N'Тимур', N'Оспанов', 0, 1, N'Шымкент', '1999-01-30', N'П-05', N'Неврология'),
    (N'Дмитрий', N'Ким', 250000, 5, N'Караганда', '1963-05-09', N'П-18', N'Кардиология'),
    (N'Дана', N'Бекова', 15000, 2, N'Астана', '2017-09-12', N'П-31', N'Педиатрия'),
    (N'Арман', N'Сулейменов', 67000, 3, N'Алматы', '1985-12-25', N'П-14', N'Хирургия'),
    (N'Виктория', N'Ли', 8000, 1, N'Алматы', '1990-04-17', N'П-07', N'Терапия'),
    (N'Нурлан', N'Сатыбалдиев', 134000, 3, N'Шымкент', '1972-08-08', N'П-22', N'Неврология'),
    (N'Сауле', N'Каримова', 31000, 2, N'Астана', '2012-02-19', N'П-33', N'Педиатрия'),
    (N'Руслан', N'Мухамеджанов', 22000, 2, N'Алматы', '1988-06-06', N'П-08', N'Терапия')
) AS v (PNAME, PFNAME, BILL, SEVERITY, CITY, BIRTHDAY, WARD, OTD)
JOIN Отделения o ON o.Название = v.OTD;
GO

INSERT INTO DOCTOR (KOD_OTDELENIYA, NAME_DOCTOR, INDEF_KOD, DOLGNOST, ZVANIE,
                    SALARY, RISE, DATA_HIRE, BIRTHDAY, POL, TEL_DOCTOR)
SELECT o.Код_отделения, v.NAME_DOCTOR, v.INDEF_KOD, v.DOLGNOST, v.ZVANIE,
       v.SALARY, v.RISE, v.DATA_HIRE, v.BIRTHDAY, v.POL, v.TEL_DOCTOR
FROM (VALUES
    (N'Хирургия', N'Ахметов Серик Болатович', N'100200301', N'заведующий', N'д.м.н', 450000, 50000, '2001-09-01', '1972-04-11', N'м', '21-45-10'),
    (N'Хирургия', N'Касымов Ренат Талгатович', N'100200302', N'врач', N'к.м.н', 300000, 20000, '2012-08-15', '1984-06-23', N'М', '21-45-11'),
    (N'Терапия', N'Нурланова Гульнара Маратовна', N'100200303', N'заведующий', N'д.м.н', 430000, 40000, '2004-03-01', '1975-09-30', N'ж', '32-18-07'),
    (N'Терапия', N'Ким Ольга Викторовна', N'100200304', N'врач', N'нет', 250000, 0, '2019-10-01', '1991-01-15', N'Ж', '32-18-08'),
    (N'Неврология', N'Сейтказин Данияр Ержанович', N'100200305', N'заведующий', N'к.м.н', 380000, 30000, '2008-02-01', '1979-12-05', N'м', '45-67-89'),
    (N'Неврология', N'Байжанов Марат Сериккалиевич', N'100200306', N'ведущий врач', N'к.м.н', 320000, 25000, '2010-09-01', '1981-03-18', N'м', '45-67-90'),
    (N'Кардиология', N'Омарова Айгуль Кайратовна', N'100200307', N'заведующий', N'д.м.н', 460000, 60000, '2000-01-10', '1970-07-27', N'ж', '53-21-40'),
    (N'Кардиология', N'Ержанов Бауыржан Алибекович', N'100200308', N'интерн', N'нет', 150000, 0, '2025-09-01', '2000-10-02', N'м', NULL),
    (N'Педиатрия', N'Жумабаев Ерлан Асхатович', N'100200309', N'заведующий', N'к.м.н', 390000, 35000, '2009-05-12', '1977-11-14', N'м', '61-02-90'),
    (N'Педиатрия', N'Дюсенова Асем Нуртасовна', N'100200310', N'врач', N'нет', 240000, 10000, '2018-04-20', '1990-02-28', N'Ж', NULL)
) AS v (OTD, NAME_DOCTOR, INDEF_KOD, DOLGNOST, ZVANIE, SALARY, RISE, DATA_HIRE, BIRTHDAY, POL, TEL_DOCTOR)
JOIN Отделения o ON o.Название = v.OTD;
GO

-- Проверка значений по умолчанию: указываем только обязательные поля
INSERT INTO DOCTOR (KOD_OTDELENIYA, NAME_DOCTOR, INDEF_KOD)
SELECT TOP 1 Код_отделения, N'Тестов Тест Тестович', N'999999999' FROM Отделения ORDER BY Код_отделения;
SELECT * FROM DOCTOR WHERE INDEF_KOD = N'999999999';   -- DOLGNOST='интерн', ZVANIE='нет', SALARY=150000, RISE=0, DATA_HIRE=сегодня
DELETE FROM DOCTOR WHERE INDEF_KOD = N'999999999';
GO

SELECT * FROM Отделения;
SELECT * FROM PATIENT;
SELECT * FROM DOCTOR;
GO

-- ИЗМЕНЕНИЕ ТАБЛИЦ: ALTER TABLE (примеры 12-15 методички)
-- Пример 12-13: удалить внешний ключ и создать заново с каскадным обновлением
ALTER TABLE PATIENT DROP CONSTRAINT FK_PATIENT_OTDELENIYA;
GO
ALTER TABLE PATIENT ADD CONSTRAINT FK_PATIENT_OTDELENIYA
    FOREIGN KEY (KOD_OTDELENIYA) REFERENCES Отделения (Код_отделения)
    ON UPDATE CASCADE ON DELETE NO ACTION;
GO

-- Пример 14: вычисляемое поле (зарплата с надбавкой)
ALTER TABLE DOCTOR ADD TOTAL_SALARY AS SALARY + RISE;
GO
SELECT NAME_DOCTOR, SALARY, RISE, TOTAL_SALARY FROM DOCTOR;
GO

-- Пример 15: добавить столбец и удалить его
ALTER TABLE PATIENT ADD PHONE NVARCHAR(15) NULL;
GO
ALTER TABLE PATIENT DROP COLUMN PHONE;
GO

-- УДАЛЕНИЕ ТАБЛИЦЫ: DROP TABLE (аналог "удалите таблицу Продавцы")
CREATE TABLE DEMO_TABLE (ID INT PRIMARY KEY, NAME NVARCHAR(20));
GO
DROP TABLE DEMO_TABLE;
GO

-- ПРОВЕРКА ОГРАНИЧЕНИЙ: каждая команда ниже ДОЛЖНА дать ошибку.
-- Раскомментируйте по одной, выполните и сделайте скриншот ошибки.
-- INSERT INTO PATIENT (PNAME, PFNAME, SEVERITY) VALUES (N'Тест', N'Тестов', 7);              -- CK_PATIENT_SEVERITY (1..5)
-- INSERT INTO PATIENT (PNAME, PFNAME, BILL) VALUES (N'Тест', N'Тестов', 600000);             -- CK_PATIENT_BILL (< 500000)
-- INSERT INTO PATIENT (PNAME, PFNAME, KOD_OTDELENIYA) VALUES (N'Тест', N'Тестов', 99999);    -- FK: нет такого отделения
-- INSERT INTO PATIENT (PNAME, PFNAME) VALUES (NULL, N'Тестов');                               -- NOT NULL
-- INSERT INTO DOCTOR (KOD_OTDELENIYA, NAME_DOCTOR, INDEF_KOD, DOLGNOST)
--        SELECT TOP 1 Код_отделения, N'Тест', N'1', N'директор' FROM Отделения;               -- CK_DOCTOR_DOLGNOST
-- INSERT INTO DOCTOR (KOD_OTDELENIYA, NAME_DOCTOR, INDEF_KOD)
--        SELECT TOP 1 Код_отделения, N'Тест', N'100200301' FROM Отделения;                   -- UNIQUE (код уже есть)
-- INSERT INTO DOCTOR (KOD_OTDELENIYA, NAME_DOCTOR, INDEF_KOD, POL)
--        SELECT TOP 1 Код_отделения, N'Тест', N'5', N'x' FROM Отделения;                     -- CK_DOCTOR_POL
-- INSERT INTO DOCTOR (KOD_OTDELENIYA, NAME_DOCTOR, INDEF_KOD, TEL_DOCTOR)
--        SELECT TOP 1 Код_отделения, N'Тест', N'6', N'123456' FROM Отделения;                -- CK_DOCTOR_TEL
-- INSERT INTO DOCTOR (KOD_OTDELENIYA, NAME_DOCTOR, INDEF_KOD, SALARY)
--        SELECT TOP 1 Код_отделения, N'Тест', N'7', 0 FROM Отделения;                        -- CK_DOCTOR_SALARY (> 0)
