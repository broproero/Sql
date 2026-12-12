-- =============================================================
-- Практическая работа №10. Создание, изменение, применение и удаление
-- функций и хранимых процедур.
-- Вариант 25. БД "Информационная система больницы" (HospitalDB)
-- Таблицы из лаб. 4: Отделения, PATIENT (пациенты), DOCTOR (врачи).
--
-- Методичка написана для SQL Server 2000 и программы Enterprise Manager,
-- а в примере DYNTAB берется таблица authors из учебной БД pubs.
-- Мы работаем в DataGrip, поэтому:
--   * вместо таблицы authors - наша таблица PATIENT;
--   * задания "мышкой" в Enterprise Manager (4, 5, 6, 7, 9, 10) сделаны
--     командами T-SQL, а где можно - средствами DataGrip (описано в комментариях).
-- GO - конец пакета. CREATE FUNCTION / CREATE PROCEDURE должна быть
-- первой командой пакета, поэтому перед ней всегда стоит GO.
-- В заданиях 4 и 6 специально показаны ошибки. Если DataGrip спросит,
-- что делать после ошибки, - нажать Ignore (продолжить).
-- Если нажать Stop в задании 4, остается включен SET PARSEONLY ON, и потом
-- любой SELECT пишет "The statement did not return a result set".
-- Тогда выполнить: SET PARSEONLY OFF;
-- =============================================================
USE HospitalDB;
GO
-- На случай, если в прошлый раз скрипт остановился на ошибке в задании 4
-- и режим "только проверка" остался включенным
SET PARSEONLY OFF;
GO

-- Удаляем старые версии объектов, если они остались от прошлого запуска
-- (DROP ... IF EXISTS). Поэтому скрипт можно запускать повторно.
DROP PROCEDURE IF EXISTS dbo.pr_Calculator, dbo.pr_DYNTAB, dbo.pr_Parse;
DROP PROCEDURE IF EXISTS dbo.pr_Hospital;
DROP FUNCTION IF EXISTS dbo.Calculator, dbo.DYNTAB, dbo.Parse, dbo.Age;
DROP USER IF EXISTS nurse;
DROP ROLE IF EXISTS hospital_role;
GO

-- -------------------------------------------------------------
-- Задание 1. Скалярная функция Calculator.
-- Задание: создать функцию Calculator, которая выполняет четыре арифметические операции «+», «-», «*» и «/» над целыми числами типа bigint. Третий параметр - знак операции, по умолчанию «*».
-- Скалярная функция возвращает ОДНО значение.
-- RETURNS bigint - тип результата, в теле обязательно RETURN.
-- @Oprt CHAR(1) = '*' - значение по умолчанию.
-- В методичке есть опечатки (BEGINT, двойные кавычки " "),
-- в T-SQL строки пишутся в одинарных кавычках ' '.
-- -------------------------------------------------------------
CREATE FUNCTION dbo.Calculator (@Opd1 BIGINT, @Opd2 BIGINT, @Oprt CHAR(1) = '*')
RETURNS BIGINT
AS
BEGIN
    DECLARE @Result BIGINT;
    SET @Result =
        CASE @Oprt
            WHEN '+' THEN @Opd1 + @Opd2
            WHEN '-' THEN @Opd1 - @Opd2
            WHEN '*' THEN @Opd1 * @Opd2
            WHEN '/' THEN @Opd1 / @Opd2
            ELSE 0                       -- неизвестная операция
        END;
    RETURN @Result;
END;
GO

-- Тест из методички: 4 + 5 = 9;  3*7 - (64/4)*2 = 21 - 32 = -11
SELECT dbo.Calculator(4, 5, '+') AS [4 + 5],
       dbo.Calculator(3, 7, '*') - dbo.Calculator(64, 4, '/') * 2 AS [3*7 - 64/4*2];
GO

-- Параметр по умолчанию: у функции его нельзя просто пропустить,
-- вместо него пишем слово DEFAULT (тогда операция = '*')
SELECT dbo.Calculator(6, 7, DEFAULT) AS [6 * 7];
GO

-- Применяем функцию к нашей БД: полная зарплата врача = ставка + надбавка
SELECT NAME_DOCTOR AS [Врач], SALARY AS [Ставка], RISE AS [Надбавка],
       dbo.Calculator(SALARY, RISE, '+') AS [Полная зарплата]
FROM DOCTOR;
GO

-- -------------------------------------------------------------
-- Задание 2. Встроенная (Inline) табличная функция DYNTAB.
-- Задание: создать функцию DYNTAB, которая возвращает таблицу: код, фамилию и имя пациентов из заданного города (в методичке - авторы из штата @State таблицы authors).
-- Inline-функция: RETURNS TABLE и в теле ОДНА команда RETURN (SELECT ...).
-- Набор столбцов задает сам SELECT, поэтому таблица "динамической структуры".
-- Вызывается в FROM, как обычная таблица.
-- -------------------------------------------------------------
CREATE FUNCTION dbo.DYNTAB (@city NVARCHAR(30))
RETURNS TABLE
AS
RETURN (
    SELECT PATIENT_ID, PFNAME, PNAME
    FROM PATIENT
    WHERE CITY = @city
);
GO

-- Проверка (как в методичке, только город вместо штата "CA")
SELECT * FROM dbo.DYNTAB(N'Алматы')
ORDER BY PFNAME, PNAME;
GO

-- -------------------------------------------------------------
-- Задание 3. Многооператорная (Multi-statement) функция Parse.
-- Задание: создать функцию Parse, которая разбивает строку на слова (разделитель - пробел) и возвращает таблицу «номер - слово».
-- Multi-statement функция: RETURNS @tabl TABLE (структура таблицы),
-- в теле сколько угодно команд, строки добавляем INSERT INTO @tabl,
-- в конце пустой RETURN.
-- В методичке строка @Str1 не укорачивается, и цикл стал бы бесконечным.
-- Здесь после каждого слова мы отрезаем его от строки.
-- -------------------------------------------------------------
CREATE FUNCTION dbo.Parse (@String NVARCHAR(500))
RETURNS @tabl TABLE (
    Number INT IDENTITY(1,1) NOT NULL,   -- номер слова
    Substr NVARCHAR(30)                  -- само слово
)
AS
BEGIN
    DECLARE @Str1 NVARCHAR(500), @Pos INT;
    SET @Str1 = LTRIM(RTRIM(@String));   -- убираем пробелы по краям

    WHILE 1 > 0                          -- "вечный" цикл, выходим через BREAK
    BEGIN
        SET @Pos = CHARINDEX(' ', @Str1);    -- где первый пробел
        IF @Pos > 0
        BEGIN
            -- слово до пробела кладем в таблицу
            INSERT INTO @tabl VALUES (SUBSTRING(@Str1, 1, @Pos - 1));
            -- отрезаем это слово, остается хвост строки
            SET @Str1 = LTRIM(SUBSTRING(@Str1, @Pos + 1, 500));
        END
        ELSE
        BEGIN
            INSERT INTO @tabl VALUES (@Str1);    -- пробелов нет - последнее слово
            BREAK;
        END
    END
    RETURN;
END;
GO

-- Тест из методички
DECLARE @TestString NVARCHAR(500);
SET @TestString = N'SQL Server 2022';
SELECT * FROM dbo.Parse(@TestString);
GO

-- Применение к нашей БД: разбить ФИО интерна на фамилию, имя и отчество
DECLARE @fio NVARCHAR(500);
SELECT @fio = NAME_DOCTOR FROM DOCTOR WHERE DOLGNOST = N'интерн';
SELECT * FROM dbo.Parse(@fio);
GO

-- -------------------------------------------------------------
-- Задание 4. Проверка синтаксиса и сохранение шаблона.
-- Задание: создать функции, проверить их синтаксис (кнопка Check Syntax в Enterprise Manager) и сохранить текст функции как шаблон (Save as Template).
-- Enterprise Manager был только в SQL Server 2000. В DataGrip:
-- * функции создаем в консоли (задания 1-3); ошибки DataGrip подчеркивает
--   красным еще до запуска;
-- * проверка синтаксиса командой: SET PARSEONLY ON - сервер только
--   проверяет текст и ничего не создает (так работает и кнопка Parse в SSMS);
-- * шаблон: выделить текст функции -> Tools -> Save as Live Template
--   (или Settings -> Editor -> Live Templates -> SQL -> "+").
--   Изменяемые места пишем как $ИМЯ$. Сокращение шаблона: fun
--   (пишем fun + Tab, и DataGrip вставляет текст шаблона).
-- -------------------------------------------------------------
-- 4.1 Проверка синтаксиса без создания функции
SET PARSEONLY ON;
GO
-- Функция с ошибкой: забыли END в конце
CREATE FUNCTION dbo.Test_syntax (@a INT)
RETURNS INT
AS
BEGIN
    RETURN @a * 2;
GO
-- Та же функция без ошибки: сообщений об ошибке нет
CREATE FUNCTION dbo.Test_syntax (@a INT)
RETURNS INT
AS
BEGIN
    RETURN @a * 2;
END;
GO
SET PARSEONLY OFF;
GO

-- Функция при проверке НЕ создалась: OBJECT_ID вернул NULL
SELECT OBJECT_ID('dbo.Test_syntax') AS [Есть ли функция Test_syntax];
GO

-- 4.2 Шаблон скалярной функции (сохранен в DataGrip как Live Template "fun").
-- $NAME$, $PARAM$, $TYPE$, $RETTYPE$, $EXPR$ - места, которые заполняем
-- при вставке шаблона. Сам шаблон не выполняется, поэтому он в комментарии.
/*
CREATE FUNCTION dbo.$NAME$ (@$PARAM$ $TYPE$)
RETURNS $RETTYPE$
AS
BEGIN
    DECLARE @Result $RETTYPE$;
    SET @Result = $EXPR$;
    RETURN @Result;
END;
*/

-- -------------------------------------------------------------
-- Задание 5. Создание и редактирование функции по шаблону.
-- Задание: по шаблону из задания 4 создать новую функцию и отредактировать ее. Функция Age по дате рождения возвращает возраст врача.
-- Заполнили шаблон "fun": NAME = Age, PARAM = birthday, TYPE = DATE,
-- RETTYPE = INT, EXPR = DATEDIFF(YEAR, @birthday, GETDATE()).
-- -------------------------------------------------------------
CREATE FUNCTION dbo.Age (@birthday DATE)
RETURNS INT
AS
BEGIN
    DECLARE @Result INT;
    SET @Result = DATEDIFF(YEAR, @birthday, GETDATE());
    RETURN @Result;
END;
GO

SELECT NAME_DOCTOR AS [Врач], BIRTHDAY AS [Дата рождения],
       dbo.Age(BIRTHDAY) AS [Возраст]
FROM DOCTOR;
GO

-- Редактирование функции (ALTER FUNCTION): если день рождения в этом году
-- еще не наступил, вычитаем 1 год
ALTER FUNCTION dbo.Age (@birthday DATE)
RETURNS INT
AS
BEGIN
    DECLARE @Result INT;
    SET @Result = DATEDIFF(YEAR, @birthday, GETDATE());
    IF DATEADD(YEAR, @Result, @birthday) > GETDATE()
        SET @Result = @Result - 1;     -- день рождения еще впереди
    RETURN @Result;
END;
GO

SELECT NAME_DOCTOR AS [Врач], BIRTHDAY AS [Дата рождения],
       dbo.Age(BIRTHDAY) AS [Возраст]
FROM DOCTOR;
GO

-- -------------------------------------------------------------
-- Задание 6. Редактирование текста функции и прав доступа.
-- Задание: открыть созданную функцию, отредактировать ее текст, а также права доступа пользователей и ролей к функциям.
-- В DataGrip: окно Database Explorer -> HospitalDB -> dbo -> routines,
-- двойной щелчок по Calculator открывает ее текст. После правки нажать
-- Submit - DataGrip сам выполнит ALTER FUNCTION. То же самое командой - ниже.
-- Права в DataGrip задаем командами GRANT / DENY / REVOKE.
-- -------------------------------------------------------------
-- 6.1 До изменения: деление на ноль дает ошибку
SELECT dbo.Calculator(10, 0, '/') AS [10 / 0];
GO

-- Изменяем текст функции: при делении на ноль возвращаем NULL
ALTER FUNCTION dbo.Calculator (@Opd1 BIGINT, @Opd2 BIGINT, @Oprt CHAR(1) = '*')
RETURNS BIGINT
AS
BEGIN
    DECLARE @Result BIGINT;
    IF @Oprt = '/' AND @Opd2 = 0
        RETURN NULL;                     -- на ноль делить нельзя
    SET @Result =
        CASE @Oprt
            WHEN '+' THEN @Opd1 + @Opd2
            WHEN '-' THEN @Opd1 - @Opd2
            WHEN '*' THEN @Opd1 * @Opd2
            WHEN '/' THEN @Opd1 / @Opd2
            ELSE 0
        END;
    RETURN @Result;
END;
GO

SELECT dbo.Calculator(10, 0, '/') AS [10 / 0],
       dbo.Calculator(10, 3, '/') AS [10 / 3];
GO

-- 6.2 Права доступа. Создаем роль и пользователя (без логина - только для проверки)
CREATE ROLE hospital_role;
CREATE USER nurse WITHOUT LOGIN;
ALTER ROLE hospital_role ADD MEMBER nurse;      -- nurse входит в роль

-- Скалярную функцию ВЫПОЛНЯЮТ -> право EXECUTE,
-- из табличной функции ВЫБИРАЮТ -> право SELECT
GRANT EXECUTE ON dbo.Calculator TO hospital_role;
GRANT SELECT  ON dbo.DYNTAB     TO hospital_role;
DENY  EXECUTE ON dbo.Age        TO nurse;       -- запрет для пользователя
GO

-- Какие права выданы на наши функции
SELECT USER_NAME(grantee_principal_id) AS [Кому],
       OBJECT_NAME(major_id) AS [Объект],
       permission_name AS [Право],
       state_desc AS [Состояние]
FROM sys.database_permissions
WHERE OBJECT_NAME(major_id) IN ('Calculator', 'DYNTAB', 'Age');
GO

-- Проверка прав от имени пользователя nurse (1 - право есть, 0 - нет)
EXECUTE AS USER = 'nurse';
SELECT HAS_PERMS_BY_NAME('dbo.Calculator', 'OBJECT', 'EXECUTE') AS [Calculator],
       HAS_PERMS_BY_NAME('dbo.DYNTAB', 'OBJECT', 'SELECT') AS [DYNTAB],
       HAS_PERMS_BY_NAME('dbo.Age', 'OBJECT', 'EXECUTE') AS [Age];
REVERT;                                          -- вернулись к своему пользователю
GO

-- -------------------------------------------------------------
-- Задание 7. Системные функции и их исходный текст.
-- Задание: посмотреть исходные тексты функций (если это возможно), вызвать системные функции в выражениях и показать результат.
-- Текст пользовательской функции хранится в базе, его показывает sp_helptext
-- (в DataGrip - двойной щелчок по функции).
-- Системные процедуры (sp_...) написаны на T-SQL, их текст тоже можно посмотреть.
-- У встроенных функций (GETDATE, LEN, UPPER ...) текста нет: они встроены
-- в сам сервер, поэтому их можно только вызывать.
-- -------------------------------------------------------------
-- Текст нашей функции
EXEC sp_helptext 'dbo.Calculator';
GO

-- Текст системной процедуры sp_helptext (хранится в системной базе)
EXEC sp_helptext 'sys.sp_helptext';
GO

-- Системные функции без аргументов и про сервер
SELECT GETDATE() AS [Сейчас], DB_NAME() AS [База], USER_NAME() AS [Пользователь];
GO

-- Встроенные функции в выражениях на нашей таблице
SELECT NAME_DOCTOR AS [Врач],
       -- строковые функции
       UPPER(LEFT(NAME_DOCTOR, CHARINDEX(' ', NAME_DOCTOR) - 1)) AS [Фамилия],
       LEN(NAME_DOCTOR) AS [Длина ФИО],
       -- функции дат
       YEAR(DATA_HIRE) AS [Год приема],
       DATEDIFF(YEAR, DATA_HIRE, GETDATE()) AS [Лет в больнице],
       -- математическая функция
       ROUND(SALARY / 22, 0) AS [Ставка за день]
FROM DOCTOR;
GO

-- -------------------------------------------------------------
-- Задание 8. Хранимые процедуры, аналогичные функциям.
-- Задание: создать три хранимые процедуры, которые делают то же, что функции Calculator, DYNTAB и Parse, и добавить в каждую дополнительный выходной параметр (OUTPUT) для результата.
-- У процедуры параметры пишутся БЕЗ скобок, RETURNS нет.
-- Результат возвращается через параметр с OUTPUT, при вызове тоже пишем OUTPUT.
-- Вызов только через EXEC. Пропущенный параметр по умолчанию в середине
-- списка заменяется словом DEFAULT.
-- -------------------------------------------------------------
-- 8.1 Процедура-калькулятор: результат в выходном параметре @Result
CREATE PROCEDURE dbo.pr_Calculator
    @Opd1 BIGINT,
    @Opd2 BIGINT,
    @Oprt CHAR(1) = '*',
    @Result BIGINT OUTPUT
AS
BEGIN
    SET @Result =
        CASE @Oprt
            WHEN '+' THEN @Opd1 + @Opd2
            WHEN '-' THEN @Opd1 - @Opd2
            WHEN '*' THEN @Opd1 * @Opd2
            WHEN '/' THEN @Opd1 / @Opd2
            ELSE 0
        END;
END;
GO

DECLARE @r1 BIGINT, @r2 BIGINT, @r3 BIGINT;
EXEC dbo.pr_Calculator 4, 5, '+', @r1 OUTPUT;
EXEC dbo.pr_Calculator 6, 7, DEFAULT, @r2 OUTPUT;           -- '*' по умолчанию
EXEC dbo.pr_Calculator @Opd1 = 64, @Opd2 = 4, @Oprt = '/',
                       @Result = @r3 OUTPUT;                -- по именам
SELECT @r1 AS [4 + 5], @r2 AS [6 * 7], @r3 AS [64 / 4];
GO

-- 8.2 Процедура-аналог DYNTAB: выводит пациентов города,
-- а в @count возвращает их количество
CREATE PROCEDURE dbo.pr_DYNTAB
    @city NVARCHAR(30),
    @count INT OUTPUT
AS
BEGIN
    SELECT PATIENT_ID, PFNAME, PNAME
    FROM PATIENT
    WHERE CITY = @city
    ORDER BY PFNAME, PNAME;

    SET @count = (SELECT COUNT(*) FROM PATIENT WHERE CITY = @city);
END;
GO

DECLARE @cnt INT;
EXEC dbo.pr_DYNTAB N'Астана', @cnt OUTPUT;
SELECT @cnt AS [Пациентов из Астаны];
GO

-- 8.3 Процедура-аналог Parse: выводит слова строки,
-- а в @count возвращает количество слов
CREATE PROCEDURE dbo.pr_Parse
    @String NVARCHAR(500),
    @count INT OUTPUT
AS
BEGIN
    DECLARE @words TABLE (Number INT IDENTITY(1,1), Substr NVARCHAR(30));
    DECLARE @Str1 NVARCHAR(500), @Pos INT;
    SET @Str1 = LTRIM(RTRIM(@String));

    WHILE 1 > 0
    BEGIN
        SET @Pos = CHARINDEX(' ', @Str1);
        IF @Pos > 0
        BEGIN
            INSERT INTO @words VALUES (SUBSTRING(@Str1, 1, @Pos - 1));
            SET @Str1 = LTRIM(SUBSTRING(@Str1, @Pos + 1, 500));
        END
        ELSE
        BEGIN
            INSERT INTO @words VALUES (@Str1);
            BREAK;
        END
    END

    SELECT * FROM @words;
    SET @count = (SELECT COUNT(*) FROM @words);
END;
GO

DECLARE @n INT;
EXEC dbo.pr_Parse N'Информационная система больницы', @n OUTPUT;
SELECT @n AS [Слов в строке];
GO

-- -------------------------------------------------------------
-- Задание 9. Редактирование хранимых процедур.
-- Задание: отредактировать созданные хранимые процедуры (в Enterprise Manager - через окно свойств процедуры).
-- В DataGrip: Database Explorer -> HospitalDB -> dbo -> routines,
-- двойной щелчок по процедуре -> правим текст -> Submit.
-- Командой: ALTER PROCEDURE (имя и права процедуры сохраняются).
-- -------------------------------------------------------------
-- 9.1 pr_Calculator: проверка деления на ноль и сообщение
ALTER PROCEDURE dbo.pr_Calculator
    @Opd1 BIGINT,
    @Opd2 BIGINT,
    @Oprt CHAR(1) = '*',
    @Result BIGINT OUTPUT
AS
BEGIN
    IF @Oprt = '/' AND @Opd2 = 0
    BEGIN
        SELECT N'Ошибка: деление на ноль' AS [Сообщение];
        SET @Result = NULL;
        RETURN;                          -- выходим из процедуры
    END
    SET @Result =
        CASE @Oprt
            WHEN '+' THEN @Opd1 + @Opd2
            WHEN '-' THEN @Opd1 - @Opd2
            WHEN '*' THEN @Opd1 * @Opd2
            WHEN '/' THEN @Opd1 / @Opd2
            ELSE 0
        END;
END;
GO

DECLARE @r BIGINT;
EXEC dbo.pr_Calculator 10, 0, '/', @r OUTPUT;
SELECT @r AS [10 / 0];
GO

-- 9.2 pr_DYNTAB: добавили название отделения (LEFT JOIN)
ALTER PROCEDURE dbo.pr_DYNTAB
    @city NVARCHAR(30),
    @count INT OUTPUT
AS
BEGIN
    SELECT p.PATIENT_ID, p.PFNAME, p.PNAME, o.Название AS [Отделение]
    FROM PATIENT p
    LEFT JOIN Отделения o ON p.KOD_OTDELENIYA = o.Код_отделения
    WHERE p.CITY = @city
    ORDER BY p.PFNAME, p.PNAME;

    SET @count = (SELECT COUNT(*) FROM PATIENT WHERE CITY = @city);
END;
GO

DECLARE @cnt INT;
EXEC dbo.pr_DYNTAB N'Алматы', @cnt OUTPUT;
SELECT @cnt AS [Пациентов из Алматы];
GO

-- 9.3 pr_Parse: добавили длину каждого слова и опцию WITH RECOMPILE
-- (процедура перекомпилируется при каждом вызове)
ALTER PROCEDURE dbo.pr_Parse
    @String NVARCHAR(500),
    @count INT OUTPUT
WITH RECOMPILE
AS
BEGIN
    DECLARE @words TABLE (Number INT IDENTITY(1,1), Substr NVARCHAR(30));
    DECLARE @Str1 NVARCHAR(500), @Pos INT;
    SET @Str1 = LTRIM(RTRIM(@String));

    WHILE 1 > 0
    BEGIN
        SET @Pos = CHARINDEX(' ', @Str1);
        IF @Pos > 0
        BEGIN
            INSERT INTO @words VALUES (SUBSTRING(@Str1, 1, @Pos - 1));
            SET @Str1 = LTRIM(SUBSTRING(@Str1, @Pos + 1, 500));
        END
        ELSE
        BEGIN
            INSERT INTO @words VALUES (@Str1);
            BREAK;
        END
    END

    SELECT Number, Substr, LEN(Substr) AS [Букв] FROM @words;
    SET @count = (SELECT COUNT(*) FROM @words);
END;
GO

DECLARE @n INT;
EXEC dbo.pr_Parse N'Информационная система больницы', @n OUTPUT;
SELECT @n AS [Слов в строке];
GO

-- -------------------------------------------------------------
-- Задание 10. Создание процедур другими способами, свойства, sp_help.
-- Задание: создать эти же процедуры другим способом (в Enterprise Manager - мастером Create Stored Procedure Wizard), проанализировать их свойства, протестировать и получить справку по процедуре через sp_help.
-- Мастера Create Stored Procedure Wizard в DataGrip нет. Поэтому:
-- * свойства процедур смотрим через sp_help и системное представление
--   sys.procedures (в DataGrip - раскрыть процедуру в Database Explorer);
-- * ту же процедуру-калькулятор создаем как ВРЕМЕННУЮ: локальную (#) и
--   глобальную (##), и как ГРУППУ процедур (имя;номер);
-- * показываем расширенную процедуру xp_msver (в Azure SQL Edge может
--   не работать - это нормально);
-- * в конце удаляем лишние процедуры командой DROP PROCEDURE.
-- -------------------------------------------------------------
-- 10.1 Справка по процедуре: sp_help
EXEC sp_help 'dbo.pr_Calculator';
GO

-- Свойства всех наших процедур: когда созданы и когда изменены
SELECT name AS [Процедура], create_date AS [Создана], modify_date AS [Изменена]
FROM sys.procedures
WHERE name LIKE 'pr[_]%';
GO

-- 10.2 Временные процедуры (хранятся в базе tempdb)
-- # - локальная: видна только в этом подключении
CREATE PROCEDURE #pr_Calc_local @a BIGINT, @b BIGINT, @res BIGINT OUTPUT
AS
SET @res = @a + @b;
GO
-- ## - глобальная: видна всем подключениям
CREATE PROCEDURE ##pr_Calc_global @a BIGINT, @b BIGINT, @res BIGINT OUTPUT
AS
SET @res = @a * @b;
GO

DECLARE @x BIGINT, @y BIGINT;
EXEC #pr_Calc_local 2, 3, @x OUTPUT;
EXEC ##pr_Calc_global 2, 3, @y OUTPUT;
SELECT @x AS [2 + 3 (локальная #)], @y AS [2 * 3 (глобальная ##)];
GO

-- 10.3 Группа процедур: одно имя, разные номера (имя;номер)
CREATE PROCEDURE dbo.pr_Hospital;1
AS
SELECT COUNT(*) AS [Пациентов] FROM PATIENT;
GO
CREATE PROCEDURE dbo.pr_Hospital;2
AS
SELECT COUNT(*) AS [Врачей] FROM DOCTOR;
GO

EXEC dbo.pr_Hospital;1
EXEC dbo.pr_Hospital;2
GO

-- 10.4 Расширенная хранимая процедура (из библиотеки .dll), лежит в базе master
EXEC master.dbo.xp_msver 'ProductName';
GO

-- 10.5 Удаление процедур (DROP PROCEDURE). Группа удаляется целиком.
DROP PROCEDURE #pr_Calc_local;
DROP PROCEDURE ##pr_Calc_global;
DROP PROCEDURE dbo.pr_Hospital;
GO

SELECT OBJECT_ID('tempdb..#pr_Calc_local') AS [#pr_Calc_local],
       OBJECT_ID('tempdb..##pr_Calc_global') AS [##pr_Calc_global],
       OBJECT_ID('dbo.pr_Hospital') AS [pr_Hospital];
GO
