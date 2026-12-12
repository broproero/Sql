-- =============================================================
-- Практическая работа №11. Создание, программирование и управление
-- триггерами.
-- Вариант 25. БД "Информационная система больницы" (HospitalDB)
-- Таблицы из лаб. 4: Отделения, PATIENT (пациенты), DOCTOR (врачи).
--
-- В методичке берется таблица authors из учебной БД pubs. У нас ее нет,
-- поэтому вместо authsmall делаем таблицу docsmall из нашей таблицы DOCTOR:
--     au_id    -> INDEF_KOD   (идентификационный код врача)
--     au_fname -> NAME_DOCTOR (ФИО врача)
--     au_lname -> DOLGNOST    (должность)
--     phone    -> TEL_DOCTOR  (телефон)
-- Триггеры: auth_del -> doc_del, auth_upd -> doc_upd, auth_ins_upd -> doc_ins_upd.
--
-- PRINT-сообщения триггеров DataGrip показывает во вкладке Output
-- (окно Services). Ошибка 3609 "The transaction ended in the trigger"
-- - это нормально: так выглядит ROLLBACK внутри триггера.
-- Если DataGrip спросит, что делать после ошибки, - нажать Ignore.
-- Если скрипт остановился после EXECUTE AS USER = 'nurse',
-- выполнить REVERT; (вернуться к своему пользователю dbo).
-- =============================================================

USE HospitalDB;
GO

-- Удаляем таблицу от прошлого запуска. Вместе с таблицей удаляются
-- и все ее триггеры, поэтому скрипт можно запускать повторно.
DROP TABLE IF EXISTS docsmall;
GO

-- Пользователь nurse (без логина) из лаб. 10 нужен, чтобы проверить
-- триггеры не от имени dbo. Если его нет - создаем.
IF USER_ID('nurse') IS NULL
    CREATE USER nurse WITHOUT LOGIN;
GO

-- -------------------------------------------------------------
-- Задание 1. Таблица docsmall и триггер doc_del на удаление.
-- Задание: создать таблицу docsmall из таблицы DOCTOR (в методичке authsmall из authors БД pubs) и запрограммировать для нее триггер doc_del, который выводит информацию о попытке удаления и количестве удаляемых строк. Пользователю dbo удаление разрешено, всем остальным - запрещено.
-- SELECT ... INTO новая_таблица - создает таблицу и сразу копирует данные.
-- Триггер FOR DELETE запускается сам при каждой команде DELETE.
-- @@ROWCOUNT в первой строке триггера = сколько строк затронула команда.
-- CURRENT_USER - имя текущего пользователя (у нас dbo).
-- ROLLBACK TRANSACTION - отменить удаление.
-- Опечатки методички: authsmoll, @@ POWCOUNT, кавычки ‘ ’ (надо ' ').
-- -------------------------------------------------------------
-- 1) Создаем таблицу docsmall с 4 столбцами и копируем в нее данные из DOCTOR
SELECT INDEF_KOD, NAME_DOCTOR, DOLGNOST, TEL_DOCTOR
INTO docsmall
FROM DOCTOR;
GO
PRINT N'Содержимое таблицы docsmall:';
SELECT * FROM docsmall;
GO

-- 2) Триггер на удаление
CREATE TRIGGER doc_del ON docsmall
FOR DELETE
AS
PRINT N'Попытка удаления ' + LTRIM(STR(@@ROWCOUNT)) + N' строк в таблице docsmall';
PRINT N'Пользователь ' + CURRENT_USER;
IF CURRENT_USER <> 'dbo'
BEGIN
    PRINT N'Удаление запрещено';
    ROLLBACK TRANSACTION;          -- отменяем удаление
END
ELSE
    PRINT N'Удаление разрешено';
GO

-- 3) Тестирование (как в методичке). Мы работаем как dbo - удаление разрешено.
DELETE FROM docsmall WHERE NAME_DOCTOR LIKE N'Ким%';
GO

-- Условие 2*2=5 всегда ложно: удаляется 0 строк, но триггер все равно срабатывает
DELETE FROM docsmall WHERE 2*2 = 5;
GO

-- Дополнительная проверка: удаление от имени другого пользователя nurse
GRANT SELECT, INSERT, UPDATE, DELETE ON docsmall TO nurse;
GO
EXECUTE AS USER = 'nurse';         -- дальше работаем как nurse
DELETE FROM docsmall WHERE DOLGNOST = N'интерн';
GO
REVERT;                            -- снова dbo
GO
SELECT * FROM docsmall WHERE DOLGNOST = N'интерн';
GO

-- -------------------------------------------------------------
-- Задание 2. Триггер doc_upd на изменение.
-- Задание: создать для таблицы docsmall триггер doc_upd, который сообщает, какие столбцы изменяются, и разрешает изменять столбец INDEF_KOD (идентификационный код, в методичке au_id) всем, кроме владельца dbo.
-- COLUMNS_UPDATED() - битовая маска измененных столбцов:
--   1 - 1-й столбец, 2 - 2-й, 4 - 3-й, 8 - 4-й.
--   (COLUMNS_UPDATED() & 1) <> 0 значит "1-й столбец изменяется".
-- UPDATE(столбец) - то же самое, но по имени столбца.
-- SET NOCOUNT ON - не выводить сообщения "N rows affected".
-- Опечатки методички: COLUMNS_UPDATE (), ! = , UPDATED вместо UPDATE.
-- -------------------------------------------------------------
CREATE TRIGGER doc_upd ON docsmall
FOR UPDATE
AS
SET NOCOUNT ON;
PRINT N'Попытка изменения данных в таблице docsmall';
IF (COLUMNS_UPDATED() & 1) <> 0    -- 1-й столбец
    PRINT N'Изменение столбца INDEF_KOD';
IF (COLUMNS_UPDATED() & 2) <> 0    -- 2-й столбец
    PRINT N'Изменение столбца NAME_DOCTOR';
IF (COLUMNS_UPDATED() & 4) <> 0    -- 3-й столбец
    PRINT N'Изменение столбца DOLGNOST';
IF UPDATE(TEL_DOCTOR)              -- 4-й столбец, по имени
    PRINT N'Изменение столбца TEL_DOCTOR';
IF CURRENT_USER = 'dbo' AND (COLUMNS_UPDATED() & 1) <> 0
BEGIN
    PRINT N'Пользователь dbo не может изменять идентификационный код врача';
    ROLLBACK TRANSACTION;
END
GO

-- Тест 1: меняем телефон и должность (как в методичке phone и au_fname) - разрешено
UPDATE docsmall
SET TEL_DOCTOR = '21-45-99', DOLGNOST = N'ведущий врач'
WHERE NAME_DOCTOR LIKE N'Касымов%';
GO
SELECT * FROM docsmall WHERE NAME_DOCTOR LIKE N'Касымов%';
GO

-- Тест 2: меняем телефон и код INDEF_KOD от имени dbo - запрещено
UPDATE docsmall
SET TEL_DOCTOR = '45-67-00', INDEF_KOD = N'100200399'
WHERE NAME_DOCTOR LIKE N'Байжанов%';
GO
SELECT * FROM docsmall WHERE NAME_DOCTOR LIKE N'Байжанов%';
GO

-- Тест 3: то же изменение от имени nurse - разрешено (запрет только для dbo)
EXECUTE AS USER = 'nurse';
UPDATE docsmall
SET TEL_DOCTOR = '45-67-00', INDEF_KOD = N'100200399'
WHERE NAME_DOCTOR LIKE N'Байжанов%';
GO
REVERT;
GO
SELECT * FROM docsmall WHERE NAME_DOCTOR LIKE N'Байжанов%';
GO

-- -------------------------------------------------------------
-- Задание 3. Триггер doc_ins_upd на добавление и изменение.
-- Задание: создать триггер для команд INSERT и UPDATE, который запрещает вносить в таблицу docsmall врача «Тестов Тест Тестович» (в методичке - автора Billy Geitsi).
-- Один триггер на две команды: FOR INSERT, UPDATE.
-- inserted - временная таблица, в ней НОВЫЕ строки (которые добавляют или
-- которые получились после UPDATE). Проверяем именно ее.
-- В методичке написано FROM authsmall и "-- inserted" в комментарии:
-- если проверять всю таблицу, триггер будет мешать любым изменениям.
-- Еще опечатки: пробел в имени "auth_ ins_upd", пропущен AND.
-- -------------------------------------------------------------
CREATE TRIGGER doc_ins_upd ON docsmall
FOR INSERT, UPDATE
AS
IF EXISTS (SELECT * FROM inserted
           WHERE NAME_DOCTOR = N'Тестов Тест Тестович')
BEGIN
    PRINT N'Недопустимо вносить врача Тестов Тест Тестович';
    ROLLBACK TRANSACTION;
END
GO

-- Тест 1 (как в методичке): переименовать врача в "Тестов Тест Тестович"
UPDATE docsmall
SET NAME_DOCTOR = N'Тестов Тест Тестович'
WHERE NAME_DOCTOR LIKE N'Дюсенова%';
GO
SELECT * FROM docsmall WHERE NAME_DOCTOR LIKE N'Дюсенова%';
GO

-- Тест 2: добавить запрещенного врача - отказ
INSERT INTO docsmall (INDEF_KOD, NAME_DOCTOR, DOLGNOST, TEL_DOCTOR)
VALUES (N'100200311', N'Тестов Тест Тестович', N'врач', '11-22-33');
GO

-- Тест 3: добавить обычного врача - разрешено
INSERT INTO docsmall (INDEF_KOD, NAME_DOCTOR, DOLGNOST, TEL_DOCTOR)
VALUES (N'100200312', N'Серикова Дана Ерлановна', N'интерн', '11-22-34');
GO
SELECT * FROM docsmall WHERE INDEF_KOD IN (N'100200311', N'100200312');
GO

-- -------------------------------------------------------------
-- Задание 4. Сведения о триггерах (sp_helptrigger, sp_helptext).
-- Задание: получить информацию о триггерах таблицы docsmall с помощью системных хранимых процедур (по методическим рекомендациям).
-- sp_helptrigger 'таблица' - список триггеров таблицы и на какие команды они.
-- sp_helptext 'триггер' - текст (код) триггера.
-- sys.triggers - системное представление со всеми триггерами базы.
-- -------------------------------------------------------------
EXEC sp_helptrigger 'docsmall';
GO

EXEC sp_helptext 'doc_ins_upd';
GO

SELECT name AS [Триггер], OBJECT_NAME(parent_id) AS [Таблица],
       is_disabled AS [Отключен], is_instead_of_trigger AS [INSTEAD OF],
       create_date AS [Создан]
FROM sys.triggers
WHERE parent_id = OBJECT_ID('docsmall');
GO

-- -------------------------------------------------------------
-- Задание 5. Триггер INSTEAD OF.
-- Задание: создать триггер INSTEAD OF, который выполняется вместо команды DELETE (по методическим рекомендациям: FOR, AFTER и INSTEAD OF).
-- AFTER (= FOR) - срабатывает ПОСЛЕ команды, команду можно отменить ROLLBACK.
-- INSTEAD OF - срабатывает ВМЕСТО команды: сама команда не выполняется.
-- deleted - временная таблица, в ней строки, которые хотели удалить.
-- -------------------------------------------------------------
CREATE TRIGGER doc_instead_del ON docsmall
INSTEAD OF DELETE
AS
SET NOCOUNT ON;
DECLARE @n INT;
SET @n = (SELECT COUNT(*) FROM deleted);    -- сколько строк хотели удалить
PRINT N'Вместо удаления: строки не удалены. Хотели удалить '
      + CAST(@n AS NVARCHAR(10)) + N' строк';
GO
DELETE FROM docsmall WHERE DOLGNOST = N'заведующий';
GO
SELECT COUNT(*) AS [Заведующих в docsmall] FROM docsmall WHERE DOLGNOST = N'заведующий';
GO

-- Отключаем и снова включаем триггер (без удаления)
DISABLE TRIGGER doc_instead_del ON docsmall;
GO
SELECT name, is_disabled FROM sys.triggers WHERE name = 'doc_instead_del';
GO
ENABLE TRIGGER doc_instead_del ON docsmall;
GO
-- Удаляем триггер INSTEAD OF, чтобы DELETE снова работал обычно
DROP TRIGGER doc_instead_del;
GO

-- -------------------------------------------------------------
-- Задание 6. Изменение, переименование и удаление триггера.
-- Задание: изменить триггер командой ALTER TRIGGER, переименовать процедурой sp_rename и удалить командой DROP TRIGGER (по методическим рекомендациям).
-- ALTER TRIGGER - новый текст триггера целиком (как ALTER PROCEDURE).
-- sp_rename 'старое_имя', 'новое_имя' - переименовать.
-- DROP TRIGGER имя - удалить.
-- -------------------------------------------------------------
-- Изменяем doc_del: число строк считаем по таблице deleted
-- и выводим ФИО удаляемых врачей
ALTER TRIGGER doc_del ON docsmall
FOR DELETE
AS
SET NOCOUNT ON;
DECLARE @n INT, @names NVARCHAR(500);
SET @n = (SELECT COUNT(*) FROM deleted);
SET @names = (SELECT STRING_AGG(NAME_DOCTOR, N', ') FROM deleted);
PRINT N'Попытка удаления ' + CAST(@n AS NVARCHAR(10)) + N' строк: ' + ISNULL(@names, N'-');
IF CURRENT_USER <> 'dbo'
BEGIN
    PRINT N'Удаление запрещено';
    ROLLBACK TRANSACTION;
END
ELSE
    PRINT N'Удаление разрешено';
GO
DELETE FROM docsmall WHERE DOLGNOST = N'интерн';
GO

-- Переименование
EXEC sp_rename 'doc_del', 'doc_delete';
GO
EXEC sp_helptrigger 'docsmall';
GO

-- Удаление
DROP TRIGGER doc_delete;
GO
EXEC sp_helptrigger 'docsmall';
GO
