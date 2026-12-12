-- =============================================================
-- Практическая работа №9. Основы программирования на Transact-SQL:
-- переменные, IF, WHILE, табличные переменные, функции, процедуры.
-- Вариант 25. БД "Информационная система больницы" (HospitalDB)
-- Таблицы из лаб. 4: Отделения, PATIENT (пациенты), DOCTOR (врачи).
-- CREATE OR ALTER - создать объект, а если он уже есть, то изменить его
-- (поэтому скрипт можно запускать повторно).
-- GO - конец пакета. CREATE FUNCTION / PROCEDURE должна быть первой командой пакета.
-- =============================================================
USE HospitalDB;
GO

-- -------------------------------------------------------------
-- Запрос 1. Временная таблица через переменную типа TABLE.
-- Задание: создать табличную переменную @rich_doctors и занести в нее
-- врачей, у которых ставка больше 300 000, вместе с полной зарплатой.
-- Табличная переменная живет только пока выполняется этот пакет.
-- -------------------------------------------------------------
DECLARE @rich_doctors TABLE (
    id     INT IDENTITY(1,1),
    name   NVARCHAR(100),
    salary MONEY
);

INSERT INTO @rich_doctors (name, salary)
SELECT NAME_DOCTOR, SALARY + RISE
FROM DOCTOR
WHERE SALARY > 300000;

SELECT * FROM @rich_doctors;
GO

-- -------------------------------------------------------------
-- Запрос 2. Условная конструкция IF ... ELSE.
-- Задание: подсчитать количество пациентов из Алматы. Если их больше 3,
-- вывести "Из Алматы много пациентов", иначе вывести их точное количество.
-- -------------------------------------------------------------
DECLARE @n INT;
SET @n = (SELECT COUNT(*) FROM PATIENT WHERE CITY = N'Алматы');

IF @n > 3
BEGIN
    SELECT N'Из Алматы много пациентов: ' + CAST(@n AS NVARCHAR(10)) AS [Сообщение];
END
ELSE
BEGIN
    SELECT N'Из Алматы всего ' + CAST(@n AS NVARCHAR(10)) + N' пациента(ов)' AS [Сообщение];
END
GO

-- -------------------------------------------------------------
-- Запрос 3. Цикл WHILE.
-- Задание: ставка интерна Ержанова растет на 10 % каждый год.
-- Через сколько лет она станет не меньше 300 000?
-- Цикл повторяется, пока условие после WHILE истинно.
-- -------------------------------------------------------------
DECLARE @salary MONEY, @years INT;
SET @years = 0;
SELECT @salary = SALARY FROM DOCTOR WHERE NAME_DOCTOR = N'Ержанов Бауыржан Алибекович';

WHILE @salary < 300000
BEGIN
    SET @salary = @salary * 1.1;   -- +10 %
    SET @years = @years + 1;       -- прошел еще один год
END

SELECT @years AS [Через сколько лет], @salary AS [Ставка тогда];
GO

-- -------------------------------------------------------------
-- Запрос 4. Скалярная функция (возвращает одно значение).
-- Задание: создать функцию fn_severity_name, которая по степени тяжести
-- (1..5) возвращает ее название: легкая, средняя или тяжелая.
-- Затем вывести пациентов с названием тяжести.
-- -------------------------------------------------------------
CREATE OR ALTER FUNCTION dbo.fn_severity_name (@s INT)
RETURNS NVARCHAR(20)
AS
BEGIN
    DECLARE @name NVARCHAR(20);
    IF @s <= 2
        SET @name = N'легкая';
    ELSE IF @s = 3
        SET @name = N'средняя';
    ELSE
        SET @name = N'тяжелая';
    RETURN @name;
END;
GO

SELECT PFNAME AS [Фамилия], SEVERITY AS [Тяжесть],
       dbo.fn_severity_name(SEVERITY) AS [Состояние]
FROM PATIENT;
GO

-- -------------------------------------------------------------
-- Запрос 5. Функция, которая возвращает таблицу.
-- Задание: создать функцию fn_patients_city с параметром @city, которая
-- выводит пациентов из этого города с отделением и палатой.
-- Вызываем ее в FROM, как таблицу.
-- -------------------------------------------------------------
CREATE OR ALTER FUNCTION dbo.fn_patients_city (@city NVARCHAR(30))
RETURNS TABLE
AS
RETURN
(
    SELECT p.PFNAME AS [Фамилия], p.PNAME AS [Имя],
           o.Название AS [Отделение], p.WARD AS [Палата]
    FROM PATIENT p
    JOIN Отделения o ON p.KOD_OTDELENIYA = o.Код_отделения
    WHERE p.CITY = @city
);
GO

SELECT * FROM dbo.fn_patients_city(N'Астана');
GO

-- -------------------------------------------------------------
-- Запрос 6. Процедура без параметров.
-- Задание: создать процедуру count_zav, которая считает количество
-- заведующих отделениями.
-- -------------------------------------------------------------
CREATE OR ALTER PROCEDURE count_zav
AS
SELECT COUNT(*) AS [Кол-во заведующих]
FROM DOCTOR
WHERE DOLGNOST = N'заведующий';
GO

EXEC count_zav;
GO

-- -------------------------------------------------------------
-- Запрос 7. Процедура с входным параметром.
-- Задание: создать процедуру count_doctor_salary, которая считает,
-- сколько врачей получают ставку не меньше заданной @sum.
-- -------------------------------------------------------------
CREATE OR ALTER PROCEDURE count_doctor_salary
    @sum MONEY
AS
SELECT COUNT(*) AS [Кол-во врачей]
FROM DOCTOR
WHERE SALARY >= @sum;
GO

EXEC count_doctor_salary 300000;
GO

-- -------------------------------------------------------------
-- Запрос 8. Процедура с входными параметрами и RETURN.
-- Задание: создать процедуру check_city, которая проверяет, живет ли
-- пациент с фамилией @fam в городе @city. Если да - вернуть 1, иначе 2.
-- RETURN возвращает число, его ловим в переменную через EXEC @r = ...
-- -------------------------------------------------------------
CREATE OR ALTER PROCEDURE check_city
    @fam NVARCHAR(30), @city NVARCHAR(30)
AS
IF (SELECT CITY FROM PATIENT WHERE PFNAME = @fam) = @city
    RETURN 1;
ELSE
    RETURN 2;
GO

DECLARE @r1 INT, @r2 INT;
EXEC @r1 = check_city N'Иванов', N'Алматы';    -- Иванов живет в Алматы
EXEC @r2 = check_city N'Петрова', N'Алматы';   -- Петрова живет в Астане
SELECT @r1 AS [Иванов из Алматы?], @r2 AS [Петрова из Алматы?];
GO

-- -------------------------------------------------------------
-- Запрос 9. Процедура обновления данных (UPDATE).
-- Задание: создать процедуру update_salary, которая повышает ставку всем
-- врачам заданной должности @dolg на @percent процентов.
-- У @percent есть значение по умолчанию 10, его можно не указывать.
-- -------------------------------------------------------------
CREATE OR ALTER PROCEDURE update_salary
    @dolg NVARCHAR(30), @percent INT = 10
AS
UPDATE DOCTOR
SET SALARY = SALARY + SALARY * @percent / 100
WHERE DOLGNOST = @dolg;
GO

SELECT NAME_DOCTOR, SALARY FROM DOCTOR WHERE DOLGNOST = N'интерн'; -- до
EXEC update_salary N'интерн';         -- процент не указан -> берется 10
SELECT NAME_DOCTOR, SALARY FROM DOCTOR WHERE DOLGNOST = N'интерн'; -- после
GO

-- -------------------------------------------------------------
-- Запрос 10. Процедура извлечения данных (SELECT).
-- Задание: создать процедуру doctors_of_otd, которая по названию
-- отделения выводит его врачей, должность и полную зарплату.
-- -------------------------------------------------------------
CREATE OR ALTER PROCEDURE doctors_of_otd
    @otd NVARCHAR(100)
AS
SELECT d.NAME_DOCTOR AS [Врач], d.DOLGNOST AS [Должность],
       d.SALARY + d.RISE AS [Зарплата]
FROM DOCTOR d
JOIN Отделения o ON d.KOD_OTDELENIYA = o.Код_отделения
WHERE o.Название = @otd;
GO

EXEC doctors_of_otd N'Хирургия';
GO
