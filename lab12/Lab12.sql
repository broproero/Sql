-- =============================================================
-- Практическая работа №12. Создание и управление транзакциями.
-- Вариант 25. БД "Информационная система больницы" (HospitalDB)
-- Таблицы из лаб. 4: Отделения, PATIENT (пациенты), DOCTOR (врачи).
--
-- Чтобы не портить таблицу DOCTOR, все опыты делаем на ее копии
-- doc_tran (ФИО, должность, зарплата). Для распределенных транзакций
-- нужна вторая база: HospitalArchive с таблицей salary_log (журнал зарплат).
-- В методичке задание 7 для БД Pubs, у нас ее нет, берем HospitalDB.
--
-- Ошибка 3903 в задании 1 так и должна быть (ROLLBACK без транзакции).
-- Если DataGrip спросит, что делать после ошибки, нажать Ignore.
-- Если скрипт остановился посреди транзакции, выполнить:
--     IF @@TRANCOUNT > 0 ROLLBACK;
--     SET IMPLICIT_TRANSACTIONS OFF;
-- =============================================================

USE HospitalDB;
GO

-- Копия врачей для опытов (удаляем старую, если скрипт запускают повторно)
DROP TABLE IF EXISTS doc_tran;
SELECT NAME_DOCTOR, DOLGNOST, SALARY
INTO doc_tran
FROM DOCTOR;
GO

-- Вторая база для распределенных транзакций (задание 2)
IF DB_ID('HospitalArchive') IS NULL
    CREATE DATABASE HospitalArchive;
GO
DROP TABLE IF EXISTS HospitalArchive.dbo.salary_log;
CREATE TABLE HospitalArchive.dbo.salary_log (
    id         INT IDENTITY PRIMARY KEY,
    name       NVARCHAR(60),
    old_salary MONEY,
    new_salary MONEY
);
GO

-- -------------------------------------------------------------
-- Задание 1. Режимы автоматического и неявного начала транзакций.
-- Задание: проверить режимы автоматического начала транзакций и неявного начала транзакций, используя переключатель IMPLICIT_TRANSACTIONS и команду COMMIT.
-- SET IMPLICIT_TRANSACTIONS OFF - автоматический режим (по умолчанию):
--   каждая команда сама является транзакцией и сразу фиксируется.
-- SET IMPLICIT_TRANSACTIONS ON - неявный режим: первая INSERT/UPDATE/DELETE/SELECT
--   сама открывает транзакцию, а закрыть ее надо самому: COMMIT или ROLLBACK.
-- @@TRANCOUNT - сколько транзакций сейчас открыто.
-- (@@OPTIONS & 2) = 2 - значит IMPLICIT_TRANSACTIONS включен.
-- -------------------------------------------------------------
-- 1) Автоматический режим (по умолчанию)
SET IMPLICIT_TRANSACTIONS OFF;
SELECT CASE WHEN (@@OPTIONS & 2) = 2 THEN 'ON' ELSE 'OFF' END AS implicit_mode;
UPDATE doc_tran SET SALARY = SALARY + 1000 WHERE DOLGNOST = N'интерн';
SELECT @@TRANCOUNT AS [открыто транзакций];
GO
ROLLBACK;    -- отменить уже нечего: UPDATE зафиксировался сам
GO
SELECT NAME_DOCTOR, SALARY FROM doc_tran WHERE DOLGNOST = N'интерн';
GO

-- 2) Неявный режим + COMMIT
SET IMPLICIT_TRANSACTIONS ON;
SELECT CASE WHEN (@@OPTIONS & 2) = 2 THEN 'ON' ELSE 'OFF' END AS implicit_mode;
UPDATE doc_tran SET SALARY = SALARY - 1000 WHERE DOLGNOST = N'интерн';  -- транзакция началась сама
SELECT @@TRANCOUNT AS [до COMMIT];
COMMIT;                                                                  -- фиксируем
SELECT @@TRANCOUNT AS [после COMMIT];
GO

-- 3) Неявный режим + ROLLBACK
DELETE FROM doc_tran WHERE DOLGNOST = N'интерн';   -- транзакция началась сама
SELECT COUNT(*) AS [интернов после DELETE], @@TRANCOUNT AS [открыто] FROM doc_tran WHERE DOLGNOST = N'интерн';
ROLLBACK;                                            -- отменяем удаление
SELECT COUNT(*) AS [интернов после ROLLBACK], @@TRANCOUNT AS [открыто] FROM doc_tran WHERE DOLGNOST = N'интерн';
COMMIT;                     -- SELECT тоже открыл транзакцию, закрываем
SET IMPLICIT_TRANSACTIONS OFF;   -- возвращаем обычный режим
GO

-- -------------------------------------------------------------
-- Задание 2. Распределенные транзакции.
-- Задание: создать несколькими способами распределенные транзакции и убедиться в корректности их выполнения.
-- Транзакция, которая меняет данные в двух базах (HospitalDB и HospitalArchive).
-- Способ 1: обычная BEGIN TRAN, в которой команды обращаются к двум базам.
-- Способ 2: BEGIN DISTRIBUTED TRANSACTION (координатор MS DTC).
-- Способ 3: SET REMOTE_PROC_TRANSACTIONS ON / sp_configure 'remote proc trans' -
--   локальная транзакция сама расширяется до распределенной при вызове
--   удаленной процедуры.
-- Имя таблицы в другой базе: база.схема.таблица (HospitalArchive.dbo.salary_log).
-- SET XACT_ABORT ON - при любой ошибке вся транзакция откатывается сама.
-- -------------------------------------------------------------
-- Способ 1: одна транзакция на две базы, все прошло успешно -> COMMIT
BEGIN TRAN;
    INSERT INTO HospitalArchive.dbo.salary_log (name, old_salary, new_salary)
    SELECT NAME_DOCTOR, SALARY, SALARY * 1.05 FROM HospitalDB.dbo.doc_tran
    WHERE DOLGNOST = N'врач';
    UPDATE HospitalDB.dbo.doc_tran SET SALARY = SALARY * 1.05
    WHERE DOLGNOST = N'врач';
COMMIT;
GO
SELECT NAME_DOCTOR, SALARY FROM HospitalDB.dbo.doc_tran WHERE DOLGNOST = N'врач';
SELECT * FROM HospitalArchive.dbo.salary_log;
GO

-- Способ 1, ошибка во второй команде -> ROLLBACK в обеих базах
BEGIN TRY
    BEGIN TRAN;
        INSERT INTO HospitalArchive.dbo.salary_log (name, old_salary, new_salary)
        VALUES (N'Ким Ольга Викторовна', 262500, 0);
        UPDATE HospitalDB.dbo.doc_tran SET SALARY = SALARY / 0   -- ошибка: деление на 0
        WHERE NAME_DOCTOR LIKE N'Ким%';
    COMMIT;
END TRY
BEGIN CATCH
    ROLLBACK;
    PRINT N'Ошибка: ' + ERROR_MESSAGE();
    PRINT N'Транзакция отменена в обеих базах';
END CATCH;
GO
SELECT COUNT(*) AS [записей в salary_log] FROM HospitalArchive.dbo.salary_log;
GO

-- Способ 2: явная распределенная транзакция
SET XACT_ABORT ON;
BEGIN DISTRIBUTED TRANSACTION;
    INSERT INTO HospitalArchive.dbo.salary_log (name, old_salary, new_salary)
    SELECT NAME_DOCTOR, SALARY, SALARY + 5000 FROM HospitalDB.dbo.doc_tran
    WHERE DOLGNOST = N'интерн';
    UPDATE HospitalDB.dbo.doc_tran SET SALARY = SALARY + 5000
    WHERE DOLGNOST = N'интерн';
    SELECT @@TRANCOUNT AS [открыто транзакций];
COMMIT TRANSACTION;
SET XACT_ABORT OFF;
GO
SELECT NAME_DOCTOR, SALARY FROM HospitalDB.dbo.doc_tran WHERE DOLGNOST = N'интерн';
SELECT * FROM HospitalArchive.dbo.salary_log;
GO

-- Способ 3: локальная транзакция сама станет распределенной,
-- если внутри нее вызвать удаленную хранимую процедуру
SET REMOTE_PROC_TRANSACTIONS ON;              -- для текущего соединения
GO
EXEC sp_configure 'remote proc trans', 1;     -- то же самое для всего сервера
RECONFIGURE;
EXEC sp_configure 'remote proc trans';
GO
EXEC sp_configure 'remote proc trans', 0;     -- возвращаем как было
RECONFIGURE;
SET REMOTE_PROC_TRANSACTIONS OFF;
GO

-- -------------------------------------------------------------
-- Задание 3. Вложенные транзакции.
-- Задание: создать вложенные транзакции, выполнив команды из методички, и проанализировать полученные результаты.
-- Каждая BEGIN TRAN увеличивает @@TRANCOUNT на 1.
-- ROLLBACK без имени откатывает ВСЕ уровни сразу (счетчик -> 0).
-- COMMIT уменьшает счетчик на 1; реально данные фиксирует только последний COMMIT.
-- #aaa - временная таблица, живет до конца соединения.
-- Опечатки методички: #aaaVALUES (нужен пробел), кавычки ‘ ’, "транзкций".
-- -------------------------------------------------------------
DROP TABLE IF EXISTS #aaa;
CREATE TABLE #aaa (cola INT);                      -- 0-й уровень
BEGIN TRAN                                         -- 1-й уровень
    INSERT INTO #aaa VALUES (111);
    BEGIN TRAN                                     -- 2-й уровень
        INSERT INTO #aaa VALUES (222);
        BEGIN TRAN                                 -- 3-й уровень
            INSERT INTO #aaa VALUES (333);
            SELECT * FROM #aaa;
            SELECT N'Вложенность транзакций', @@TRANCOUNT;
ROLLBACK TRAN;
SELECT * FROM #aaa;                                -- откат на 0-й уровень
SELECT N'Вложенность транзакций', @@TRANCOUNT;
GO

-- Для сравнения: те же уровни, но закрываем через COMMIT
BEGIN TRAN;                               -- 1
    INSERT INTO #aaa VALUES (111);
    BEGIN TRAN;                           -- 2
        INSERT INTO #aaa VALUES (222);
    COMMIT;                               -- счетчик 2 -> 1, ничего еще не записано
    SELECT N'После внутреннего COMMIT' AS step, @@TRANCOUNT AS trancount;
COMMIT;                                   -- счетчик 1 -> 0, вот теперь записано
SELECT N'После внешнего COMMIT' AS step, @@TRANCOUNT AS trancount;
SELECT * FROM #aaa;
GO

-- -------------------------------------------------------------
-- Задание 4. COMMIT и ROLLBACK для автоматических, неявных и явных транзакций.
-- Задание: написать пример пакета запросов с использованием команд COMMIT и ROLLBACK для автоматических, неявных и явных транзакций.
-- Автоматическая: одна команда = одна транзакция, COMMIT не нужен.
-- Неявная: IMPLICIT_TRANSACTIONS ON, начало само, конец - COMMIT/ROLLBACK.
-- Явная: BEGIN TRAN ... COMMIT или ROLLBACK, решаем сами по условию.
-- Правило задачи: зарплата врача не должна быть больше 500000.
-- -------------------------------------------------------------
-- а) Автоматическая транзакция: команда фиксируется сама
UPDATE doc_tran SET SALARY = SALARY + 2000 WHERE DOLGNOST = N'ведущий врач';
GO
-- б) Неявная транзакция: начало само, конец ROLLBACK
SET IMPLICIT_TRANSACTIONS ON;
UPDATE doc_tran SET SALARY = 0 WHERE DOLGNOST = N'ведущий врач';
ROLLBACK;                 -- передумали, зарплату 0 отменяем
SET IMPLICIT_TRANSACTIONS OFF;
GO
SELECT NAME_DOCTOR, SALARY FROM doc_tran WHERE DOLGNOST = N'ведущий врач';
GO

-- в) Явная транзакция: COMMIT или ROLLBACK по условию
-- Повышение на 5%: никто не получает больше 500000 -> COMMIT
BEGIN TRAN;
UPDATE doc_tran SET SALARY = SALARY * 1.05 WHERE DOLGNOST = N'заведующий';
IF EXISTS (SELECT * FROM doc_tran WHERE SALARY > 500000)
BEGIN
    ROLLBACK;
    PRINT N'Повышение на 5% отменено: зарплата больше 500000';
END
ELSE
BEGIN
    COMMIT;
    PRINT N'Повышение на 5% сохранено';
END;
GO
-- Еще повышение на 5%: у Омаровой будет 507150 -> ROLLBACK
BEGIN TRAN;
UPDATE doc_tran SET SALARY = SALARY * 1.05 WHERE DOLGNOST = N'заведующий';
IF EXISTS (SELECT * FROM doc_tran WHERE SALARY > 500000)
BEGIN
    ROLLBACK;
    PRINT N'Повышение на 5% отменено: зарплата больше 500000';
END
ELSE
BEGIN
    COMMIT;
    PRINT N'Повышение на 5% сохранено';
END;
GO
SELECT NAME_DOCTOR, SALARY FROM doc_tran WHERE DOLGNOST = N'заведующий';
GO

-- -------------------------------------------------------------
-- Задание 5. Средства оптимизации при откате транзакций.
-- Задание: написать пример пакета команд, иллюстрирующих использование средств оптимизации при откате транзакций.
-- Откатывать всю большую транзакцию долго. Средства, чтобы откатить меньше:
-- SAVE TRAN имя - точка сохранения; ROLLBACK TRAN имя откатывает только
--   до этой точки, а транзакция остается открытой (@@TRANCOUNT не меняется).
-- TRY/CATCH + XACT_STATE() - при ошибке откатываем сразу, не продолжая работу.
-- Транзакции делаем короткими: меньше команд - быстрее откат.
-- -------------------------------------------------------------
-- Точка сохранения: откатываем только часть транзакции
BEGIN TRAN;
    INSERT INTO doc_tran VALUES (N'Новиков Петр Ильич', N'интерн', 180000);   -- нужная часть
    SAVE TRAN before_delete;                                                   -- точка сохранения
    DELETE FROM doc_tran WHERE DOLGNOST = N'врач';                            -- ошибочная часть
    SELECT COUNT(*) AS [врачей после DELETE] FROM doc_tran WHERE DOLGNOST = N'врач';
    ROLLBACK TRAN before_delete;                       -- отменяем только DELETE
    SELECT @@TRANCOUNT AS [транзакция еще открыта];
COMMIT;                                                -- INSERT сохраняется
GO
SELECT DOLGNOST, COUNT(*) AS [кол-во] FROM doc_tran GROUP BY DOLGNOST;
GO

-- TRY/CATCH: при ошибке откатываем сразу, остальные команды не выполняются
BEGIN TRY
    BEGIN TRAN;
        UPDATE doc_tran SET SALARY = SALARY + 1000 WHERE DOLGNOST = N'интерн';
        INSERT INTO doc_tran VALUES (N'Ошибкин', N'врач', 'много');   -- ошибка типа
        UPDATE doc_tran SET SALARY = SALARY + 1000 WHERE DOLGNOST = N'врач';
    COMMIT;
END TRY
BEGIN CATCH
    PRINT N'Ошибка: ' + ERROR_MESSAGE();
    PRINT N'XACT_STATE = ' + CAST(XACT_STATE() AS NVARCHAR(5));
    IF XACT_STATE() <> 0 ROLLBACK;
    PRINT N'Откат выполнен, @@TRANCOUNT = ' + CAST(@@TRANCOUNT AS NVARCHAR(5));
END CATCH;
GO
SELECT NAME_DOCTOR, SALARY FROM doc_tran WHERE DOLGNOST = N'интерн';
GO

-- -------------------------------------------------------------
-- Задание 6. Физическая и логическая архитектура журнала транзакций.
-- Задание: используя средства MS SQL Server, изучить физическую и логическую архитектуру журнала транзакций.
-- Физически журнал - это файл .ldf рядом с файлом данных .mdf.
-- Внутри файл делится на виртуальные журналы VLF (sys.dm_db_log_info).
-- Логически журнал - это цепочка записей, у каждой свой номер LSN
--   (fn_dblog показывает записи: начало транзакции, изменение строки, COMMIT).
-- DBCC SQLPERF(LOGSPACE) - размер журнала и сколько процентов занято.
-- CHECKPOINT - контрольная точка: записать измененные страницы на диск.
-- -------------------------------------------------------------
-- Физическая архитектура: файлы базы
SELECT name, type_desc, physical_name, size * 8 / 1024 AS size_mb
FROM sys.database_files;
-- Модель восстановления и что мешает очистке журнала
SELECT name, recovery_model_desc, log_reuse_wait_desc
FROM sys.databases WHERE name = 'HospitalDB';
-- Размер и заполнение журнала
SELECT total_log_size_in_bytes / 1024 AS log_kb,
       used_log_space_in_bytes / 1024 AS used_kb,
       used_log_space_in_percent AS used_percent
FROM sys.dm_db_log_space_usage;
GO

-- Логическая архитектура 1: виртуальные журналы (VLF) внутри файла .ldf
SELECT vlf_sequence_number, vlf_size_mb, vlf_active, vlf_status
FROM sys.dm_db_log_info(DB_ID());
GO

-- Логическая архитектура 2: записи журнала одной транзакции
CHECKPOINT;                         -- контрольная точка
GO
BEGIN TRAN upd_intern;
UPDATE doc_tran SET SALARY = SALARY + 100 WHERE NAME_DOCTOR LIKE N'Ержанов%';
COMMIT TRAN upd_intern;
GO
SELECT [Current LSN], Operation, [Transaction Name], AllocUnitName
FROM fn_dblog(NULL, NULL)
WHERE [Transaction ID] IN (SELECT [Transaction ID] FROM fn_dblog(NULL, NULL)
                           WHERE [Transaction Name] = 'upd_intern');
GO

-- -------------------------------------------------------------
-- Задание 7. Интервал контрольных точек (sp_configure).
-- Задание: с помощью системной хранимой процедуры sp_configure изменить интервал контрольных точек (в методичке для БД Pubs, у нас HospitalDB).
-- 'recovery interval (min)' - через сколько минут сервер делает контрольную точку
--   (0 = автоматически, примерно раз в минуту). Это параметр всего сервера,
--   поэтому сначала включаем 'show advanced options'.
-- RECONFIGURE - применить новое значение.
-- Для одной базы: ALTER DATABASE ... SET TARGET_RECOVERY_TIME = N SECONDS.
-- -------------------------------------------------------------
EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;
GO
EXEC sp_configure 'recovery interval (min)', 5;    -- контрольная точка раз в 5 минут
RECONFIGURE;
GO
EXEC sp_configure 'recovery interval (min)';
GO

-- Для одной нашей базы
ALTER DATABASE HospitalDB SET TARGET_RECOVERY_TIME = 120 SECONDS;
GO
SELECT name, target_recovery_time_in_seconds
FROM sys.databases WHERE name = 'HospitalDB';
GO
-- Возвращаем значения по умолчанию
ALTER DATABASE HospitalDB SET TARGET_RECOVERY_TIME = 60 SECONDS;
EXEC sp_configure 'recovery interval (min)', 0;
RECONFIGURE;
GO

-- -------------------------------------------------------------
-- Задание 8. Все варианты команд управления транзакциями.
-- Задание: уточнить синтаксис команд управления транзакциями и написать пример пакета с использованием всех вариантов этих команд.
-- BEGIN { TRAN | TRANSACTION } [имя | @переменная] [WITH MARK 'описание']
-- BEGIN DISTRIBUTED { TRAN | TRANSACTION } [имя]
-- SAVE { TRAN | TRANSACTION } имя_точки
-- COMMIT [ TRAN | TRANSACTION ] [имя]   или   COMMIT [WORK]
-- ROLLBACK [ TRAN | TRANSACTION ] [имя | имя_точки]   или   ROLLBACK [WORK]
-- @@TRANCOUNT - число открытых транзакций.
-- -------------------------------------------------------------
-- 1) Имя транзакции + метка в журнале + точка сохранения
BEGIN TRANSACTION raise_zav WITH MARK N'Повышение заведующим';
    UPDATE doc_tran SET SALARY = SALARY + 1000 WHERE DOLGNOST = N'заведующий';
    SAVE TRANSACTION point1;
    UPDATE doc_tran SET SALARY = 0 WHERE DOLGNOST = N'заведующий';
    ROLLBACK TRANSACTION point1;          -- откат до точки, транзакция открыта
COMMIT TRANSACTION raise_zav;
GO
-- 2) Имя в переменной, короткое слово TRAN
DECLARE @t NVARCHAR(32) = N'raise_vrach';
BEGIN TRAN @t;
    UPDATE doc_tran SET SALARY = SALARY + 1000 WHERE DOLGNOST = N'врач';
COMMIT TRAN @t;
GO
-- 3) Слово WORK
BEGIN TRAN;
    DELETE FROM doc_tran;
ROLLBACK WORK;                            -- удаление отменено
GO
BEGIN TRAN;
    UPDATE doc_tran SET SALARY = SALARY + 1000 WHERE DOLGNOST = N'интерн';
COMMIT WORK;
GO
-- 4) Самая короткая форма
BEGIN TRAN;
    PRINT N'Открыто транзакций: ' + CAST(@@TRANCOUNT AS NVARCHAR(5));
COMMIT;
PRINT N'Открыто транзакций: ' + CAST(@@TRANCOUNT AS NVARCHAR(5));
GO
SELECT DOLGNOST, COUNT(*) AS [кол-во], SUM(SALARY) AS [сумма зарплат]
FROM doc_tran GROUP BY DOLGNOST;
GO
