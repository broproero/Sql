-- =============================================================
-- Практическая работа №13. Создание, применение и управление курсорами.
-- Вариант 25. БД "Информационная система больницы" (HospitalDB)
-- Таблицы из лаб. 4: Отделения, PATIENT (пациенты), DOCTOR (врачи).
--
-- В методичке курсор строится по таблицам authors, titleauthor, titles БД pubs.
-- У нас их нет, поэтому берем DOCTOR + Отделения:
--     authors (авторы)       -> DOCTOR (врачи)
--     titles  (книги)        -> Отделения
--     state <> 'CA'          -> отделение не Хирургия
--     price*sales - advance  -> SALARY + RISE (зарплата + надбавка)
-- Для изменения строк через курсор (задания 4, 5) используем копию врачей
-- doc_cur, чтобы не портить таблицу DOCTOR.
--
-- Курсоры GLOBAL живут до конца соединения. Если скрипт остановился,
-- а курсор остался открытым: CLOSE имя; DEALLOCATE имя;
-- =============================================================

USE HospitalDB;
GO

-- Если курсор curs остался от прошлого запуска, освобождаем его
-- (CURSOR_STATUS = -3 значит, что курсора нет)
IF CURSOR_STATUS('global', 'curs') >= -1
    DEALLOCATE curs;
GO

-- Копия врачей для заданий 4 и 5. Первичный ключ нужен курсору KEYSET.
DROP TABLE IF EXISTS doc_cur;
SELECT KOD_DOCTOR, NAME_DOCTOR, DOLGNOST, SALARY, TEL_DOCTOR
INTO doc_cur
FROM DOCTOR;
ALTER TABLE doc_cur ADD PRIMARY KEY (KOD_DOCTOR);
GO

-- -------------------------------------------------------------
-- Задание 1. Курсор curs: создание, открытие, выборка, закрытие и освобождение.
-- Задание: создать курсор curs (в методичке для таблицы authors БД pubs, у нас для врачей HospitalDB): создание, открытие, выборка данных с подсчетом итоговой суммы, закрытие и освобождение курсора.
-- DECLARE имя CURSOR GLOBAL SCROLL KEYSET TYPE_WARNING FOR SELECT ... FOR UPDATE
--   GLOBAL   - курсор виден во всех пакетах соединения
--   SCROLL   - можно двигаться в любую сторону (FIRST, LAST, ABSOLUTE ...)
--   KEYSET   - ключевой курсор: набор ключей строк сохраняется в tempdb
--   TYPE_WARNING - предупредить, если сервер сменит тип курсора
-- @@CURSOR_ROWS - сколько строк в открытом курсоре.
-- Ошибки методички: @@ перед именами переменных (у локальных - один @),
--   timyint, titles_id, @@Count вместо @@Count1, @@VAdrance;
--   условие @@Count1 < @@CURSOR_ROWS теряет последнюю строку, нужно <=.
-- -------------------------------------------------------------
-- 1) Создание курсора
DECLARE curs CURSOR
GLOBAL SCROLL KEYSET TYPE_WARNING
FOR SELECT d.NAME_DOCTOR, d.DOLGNOST, d.TEL_DOCTOR, o.Название,
           d.SALARY, d.RISE
    FROM DOCTOR d INNER JOIN Отделения o
         ON d.KOD_OTDELENIYA = o.Код_отделения
    WHERE o.Название <> N'Хирургия'
FOR UPDATE;
GO
-- 2) Открытие курсора
OPEN curs;
SELECT @@CURSOR_ROWS AS [строк в курсоре];
GO

-- 3) Выборка данных: проходим все строки и считаем итог
DECLARE @VName NVARCHAR(60), @VDolg NVARCHAR(30), @VPhone CHAR(8),
        @VOtd NVARCHAR(50), @VSalary MONEY, @VRise MONEY,
        @Count1 INT, @Var1 MONEY;
SET @Count1 = 1;
SET @Var1 = 0;
WHILE @Count1 <= @@CURSOR_ROWS
BEGIN
    IF @Count1 = 1
        FETCH ABSOLUTE 1 FROM curs
        INTO @VName, @VDolg, @VPhone, @VOtd, @VSalary, @VRise;
    ELSE
        FETCH curs
        INTO @VName, @VDolg, @VPhone, @VOtd, @VSalary, @VRise;
    PRINT CAST(@Count1 AS NVARCHAR(3)) + N'. ' + @VName + N' (' + @VOtd + N'): '
          + CAST(@VSalary + @VRise AS NVARCHAR(20));
    SET @Count1 = @Count1 + 1;
    SET @Var1 = @Var1 + @VSalary + @VRise;
END;
SELECT N'Итого фонд зарплаты:' AS [ ], @Var1 AS [сумма];
GO

-- Проверка без курсора: та же сумма одним запросом
SELECT SUM(d.SALARY + d.RISE) AS [сумма без курсора]
FROM DOCTOR d INNER JOIN Отделения o ON d.KOD_OTDELENIYA = o.Код_отделения
WHERE o.Название <> N'Хирургия';
GO
-- 4) Закрытие и освобождение курсора
CLOSE curs;
DEALLOCATE curs;
GO

-- -------------------------------------------------------------
-- Задание 2. Последовательный курсор и цикл по @@FETCH_STATUS.
-- Задание: создать последовательный курсор (FORWARD_ONLY) и вывести с его помощью пациентов со степенью тяжести 3 и выше.
-- Самая частая схема курсора:
--   DECLARE - OPEN - FETCH NEXT - WHILE @@FETCH_STATUS = 0 (FETCH NEXT в конце цикла)
--   - CLOSE - DEALLOCATE.
-- @@FETCH_STATUS: 0 - строка получена, -1 - строк больше нет, -2 - строка удалена.
-- LOCAL - курсор виден только в этом пакете.
-- -------------------------------------------------------------
DECLARE @fam NVARCHAR(50), @name NVARCHAR(50), @city NVARCHAR(50), @sev INT;

DECLARE pat_cur CURSOR LOCAL FORWARD_ONLY
FOR SELECT PFNAME, PNAME, CITY, SEVERITY
    FROM PATIENT
    WHERE SEVERITY >= 3
    ORDER BY SEVERITY DESC;

OPEN pat_cur;
FETCH NEXT FROM pat_cur INTO @fam, @name, @city, @sev;
WHILE @@FETCH_STATUS = 0
BEGIN
    PRINT @fam + N' ' + @name + N', ' + @city + N', тяжесть ' + CAST(@sev AS NVARCHAR(2));
    FETCH NEXT FROM pat_cur INTO @fam, @name, @city, @sev;
END;
PRINT N'@@FETCH_STATUS после цикла = ' + CAST(@@FETCH_STATUS AS NVARCHAR(3));
CLOSE pat_cur;
DEALLOCATE pat_cur;
GO

-- -------------------------------------------------------------
-- Задание 3. Прокручиваемый курсор: все варианты FETCH.
-- Задание: создать прокручиваемый курсор (SCROLL) и проверить все варианты выборки FETCH: NEXT, PRIOR, FIRST, LAST, ABSOLUTE n, RELATIVE n.
-- FIRST / LAST - первая / последняя строка.
-- NEXT / PRIOR - следующая / предыдущая.
-- ABSOLUTE n - строка номер n (с конца, если n < 0).
-- RELATIVE n - на n строк вперед от текущей (назад, если n < 0).
-- Для FORWARD_ONLY курсора доступна только NEXT.
-- -------------------------------------------------------------
DECLARE @otd NVARCHAR(50);
DECLARE otd_cur CURSOR LOCAL SCROLL STATIC
FOR SELECT Название FROM Отделения ORDER BY Код_отделения;
OPEN otd_cur;
PRINT N'Строк в курсоре: ' + CAST(@@CURSOR_ROWS AS NVARCHAR(5));

FETCH FIRST FROM otd_cur INTO @otd;       PRINT N'FIRST        -> ' + @otd;
FETCH LAST FROM otd_cur INTO @otd;        PRINT N'LAST         -> ' + @otd;
FETCH PRIOR FROM otd_cur INTO @otd;       PRINT N'PRIOR        -> ' + @otd;
FETCH ABSOLUTE 3 FROM otd_cur INTO @otd;  PRINT N'ABSOLUTE 3   -> ' + @otd;
FETCH RELATIVE 2 FROM otd_cur INTO @otd;  PRINT N'RELATIVE 2   -> ' + @otd;
FETCH RELATIVE -1 FROM otd_cur INTO @otd; PRINT N'RELATIVE -1  -> ' + @otd;
FETCH NEXT FROM otd_cur INTO @otd;        PRINT N'NEXT         -> ' + @otd;
FETCH ABSOLUTE -2 FROM otd_cur INTO @otd; PRINT N'ABSOLUTE -2  -> ' + @otd;
FETCH ABSOLUTE 10 FROM otd_cur INTO @otd;
PRINT N'ABSOLUTE 10  -> @@FETCH_STATUS = ' + CAST(@@FETCH_STATUS AS NVARCHAR(3));
CLOSE otd_cur;
DEALLOCATE otd_cur;
GO

-- -------------------------------------------------------------
-- Задание 4. Типы курсоров: STATIC, KEYSET, DYNAMIC.
-- Задание: сравнить статический, ключевой и динамический курсоры: открыть их, изменить и добавить строки в таблице и посмотреть, что видит каждый курсор.
-- STATIC  - снимок данных в tempdb: изменения таблицы после OPEN не видны.
-- KEYSET  - в tempdb хранятся только ключи: видны новые значения строк,
--           но не видны новые строки. Нужен уникальный ключ в таблице.
-- DYNAMIC - ничего не хранит, видит все изменения и новые строки.
-- @@CURSOR_ROWS: число строк, у DYNAMIC -1 (заранее неизвестно).
-- -------------------------------------------------------------
DECLARE c_static CURSOR GLOBAL SCROLL STATIC
    FOR SELECT NAME_DOCTOR, SALARY FROM doc_cur WHERE DOLGNOST = N'интерн';
DECLARE c_keyset CURSOR GLOBAL SCROLL KEYSET
    FOR SELECT NAME_DOCTOR, SALARY FROM doc_cur WHERE DOLGNOST = N'интерн';
DECLARE c_dynamic CURSOR GLOBAL SCROLL DYNAMIC
    FOR SELECT NAME_DOCTOR, SALARY FROM doc_cur WHERE DOLGNOST = N'интерн';
GO
OPEN c_static;  PRINT N'STATIC  @@CURSOR_ROWS = ' + CAST(@@CURSOR_ROWS AS NVARCHAR(5));
OPEN c_keyset;  PRINT N'KEYSET  @@CURSOR_ROWS = ' + CAST(@@CURSOR_ROWS AS NVARCHAR(5));
OPEN c_dynamic; PRINT N'DYNAMIC @@CURSOR_ROWS = ' + CAST(@@CURSOR_ROWS AS NVARCHAR(5));
GO
-- После открытия меняем таблицу: зарплата интерна и новый интерн
UPDATE doc_cur SET SALARY = 200000 WHERE DOLGNOST = N'интерн';
INSERT INTO doc_cur (NAME_DOCTOR, DOLGNOST, SALARY) VALUES (N'Новиков Петр Ильич', N'интерн', 180000);
GO

FETCH FIRST FROM c_static;   FETCH NEXT FROM c_static;
FETCH FIRST FROM c_keyset;   FETCH NEXT FROM c_keyset;
FETCH FIRST FROM c_dynamic;  FETCH NEXT FROM c_dynamic;
GO
CLOSE c_static;  DEALLOCATE c_static;
CLOSE c_keyset;  DEALLOCATE c_keyset;
CLOSE c_dynamic; DEALLOCATE c_dynamic;
GO

-- -------------------------------------------------------------
-- Задание 5. Изменение и удаление строк через курсор.
-- Задание: с помощью курсора изменить и удалить строки таблицы (UPDATE и DELETE ... WHERE CURRENT OF): врачам повысить зарплату на 10%, интернов удалить.
-- FOR UPDATE OF столбец - курсор разрешает менять этот столбец.
-- UPDATE таблица SET ... WHERE CURRENT OF курсор - изменить текущую строку.
-- DELETE FROM таблица WHERE CURRENT OF курсор - удалить текущую строку.
-- -------------------------------------------------------------
DECLARE @id INT, @name NVARCHAR(60), @dolg NVARCHAR(30);
DECLARE upd_cur CURSOR LOCAL
FOR SELECT KOD_DOCTOR, NAME_DOCTOR, DOLGNOST FROM doc_cur
FOR UPDATE OF SALARY;
OPEN upd_cur;
FETCH NEXT FROM upd_cur INTO @id, @name, @dolg;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF @dolg = N'врач'
    BEGIN
        UPDATE doc_cur SET SALARY = SALARY * 1.1 WHERE CURRENT OF upd_cur;
        PRINT N'Повышена зарплата: ' + @name;
    END
    ELSE IF @dolg = N'интерн'
    BEGIN
        DELETE FROM doc_cur WHERE CURRENT OF upd_cur;
        PRINT N'Удален: ' + @name;
    END;
    FETCH NEXT FROM upd_cur INTO @id, @name, @dolg;
END;
CLOSE upd_cur;
DEALLOCATE upd_cur;
GO
SELECT NAME_DOCTOR, DOLGNOST, SALARY FROM doc_cur;
GO

-- -------------------------------------------------------------
-- Задание 6. Сведения о курсорах и курсорная переменная.
-- Задание: получить сведения о курсоре с помощью системных функций и хранимых процедур (CURSOR_STATUS, sp_describe_cursor, sys.dm_exec_cursors) и использовать курсорную переменную.
-- CURSOR_STATUS('global', 'имя'): 1 - открыт, -1 - закрыт, -3 - не существует.
-- sp_describe_cursor - свойства курсора (тип, прокрутка, число строк).
-- sys.dm_exec_cursors(@@SPID) - все курсоры текущего соединения.
-- Курсорная переменная: DECLARE @c CURSOR; SET @c = CURSOR FOR ...; OPEN @c.
-- -------------------------------------------------------------
DECLARE info_cur CURSOR GLOBAL SCROLL KEYSET
FOR SELECT NAME_DOCTOR FROM DOCTOR WHERE ZVANIE = N'д.м.н';
OPEN info_cur;
SELECT CURSOR_STATUS('global', 'info_cur') AS [статус после OPEN];
GO
-- Свойства курсора через системную процедуру
DECLARE @rep CURSOR;
EXEC sp_describe_cursor @cursor_return = @rep OUTPUT,
     @cursor_source = N'global', @cursor_identity = N'info_cur';
FETCH NEXT FROM @rep;
CLOSE @rep; DEALLOCATE @rep;
GO
-- Все курсоры текущего соединения
SELECT name, properties, is_open FROM sys.dm_exec_cursors(@@SPID);
GO
CLOSE info_cur;
SELECT CURSOR_STATUS('global', 'info_cur') AS [после CLOSE];
DEALLOCATE info_cur;
SELECT CURSOR_STATUS('global', 'info_cur') AS [после DEALLOCATE];
GO

-- Курсорная переменная вместо имени курсора
DECLARE @c CURSOR, @otd NVARCHAR(50), @n INT;
SET @c = CURSOR FOR
    SELECT o.Название,
           (SELECT COUNT(*) FROM PATIENT p WHERE p.KOD_OTDELENIYA = o.Код_отделения)
    FROM Отделения o;
OPEN @c;
FETCH NEXT FROM @c INTO @otd, @n;
WHILE @@FETCH_STATUS = 0
BEGIN
    PRINT @otd + N': пациентов ' + CAST(@n AS NVARCHAR(5));
    FETCH NEXT FROM @c INTO @otd, @n;
END;
CLOSE @c;
DEALLOCATE @c;
GO
