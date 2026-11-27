-- IT332 | Library Management System | Constraints and testing
-- Taef Aljarboa | Group 3
-- Load Library_Database.sql into a test copy, select that database, and run this
-- whole file in a fresh MySQL session (8.0.16+). Example command:
--   mysql -u your_user -p library_test < Constraints_Testing.sql
-- MySQL Workbench: select the test schema and execute the entire script.
-- The test account needs SELECT, INSERT, UPDATE, DELETE, CREATE TEMPORARY TABLES,
-- CREATE ROUTINE, EXECUTE and ALTER ROUTINE on the test copy. Run one suite per
-- copy at a time. All test rows are rolled back. AUTO_INCREMENT numbers can skip.

SET @ct_old_mode = @@SESSION.sql_mode;
SET @ct_old_fk = @@SESSION.foreign_key_checks;
SET @ct_old_unique = @@SESSION.unique_checks;
SET SESSION sql_mode = IF(FIND_IN_SET('STRICT_TRANS_TABLES', @ct_old_mode)
    OR FIND_IN_SET('STRICT_ALL_TABLES', @ct_old_mode), @ct_old_mode,
    CONCAT_WS(',', NULLIF(@ct_old_mode, ''), 'STRICT_TRANS_TABLES'));
SET SESSION foreign_key_checks = 1;
SET SESSION unique_checks = 1;

-- Audit the seven project tables before testing their behavior.
SELECT DATABASE() AS test_database, VERSION() AS mysql_version,
       @@SESSION.sql_mode AS sql_mode, @@SESSION.foreign_key_checks AS fk_checks;
SELECT table_name, MAX(IF(column_key = 'PRI', column_name, NULL)) AS primary_key,
       GROUP_CONCAT(IF(is_nullable = 'NO' AND column_key <> 'PRI', column_name, NULL)
                    ORDER BY ordinal_position SEPARATOR ', ') AS other_required_columns,
       GROUP_CONCAT(IF(is_nullable = 'YES', column_name, NULL)
                    ORDER BY ordinal_position SEPARATOR ', ') AS nullable_columns
FROM information_schema.columns
WHERE table_schema = DATABASE()
  AND table_name IN ('Authors','Categories','Books','Members','Users','Book_Copies','Checkouts')
GROUP BY table_name ORDER BY table_name;

SELECT tc.table_name, tc.constraint_name, k.column_name AS unique_column
FROM information_schema.table_constraints AS tc
JOIN information_schema.key_column_usage AS k
  USING (constraint_schema, table_name, constraint_name)
WHERE tc.table_schema = DATABASE() AND tc.constraint_type = 'UNIQUE'
  AND tc.table_name IN ('Authors','Categories','Books','Members','Users','Book_Copies','Checkouts')
ORDER BY tc.table_name, tc.constraint_name;

SELECT k.constraint_name, k.table_name AS child_table, k.column_name AS child_column,
       k.referenced_table_name AS parent_table, k.referenced_column_name AS parent_column,
       r.delete_rule, r.update_rule
FROM information_schema.key_column_usage AS k
JOIN information_schema.referential_constraints AS r
  USING (constraint_schema, table_name, constraint_name)
WHERE k.table_schema = DATABASE() AND k.table_name IN ('Books','Book_Copies','Checkouts')
  AND k.referenced_table_name IS NOT NULL ORDER BY k.table_name, k.ordinal_position, k.constraint_name;

SELECT tc.table_name, tc.constraint_name, cc.check_clause, tc.enforced
FROM information_schema.table_constraints AS tc
JOIN information_schema.check_constraints AS cc USING (constraint_schema, constraint_name)
WHERE tc.table_schema = DATABASE() AND tc.table_name = 'Checkouts'
  AND tc.constraint_type = 'CHECK' ORDER BY tc.constraint_name;

-- The temporary table holds MySQL's actual error numbers or observed counts.
DROP TEMPORARY TABLE IF EXISTS it332_ct_results;
CREATE TEMPORARY TABLE it332_ct_results (
    test_id VARCHAR(4) PRIMARY KEY, family VARCHAR(24) NOT NULL,
    test_case VARCHAR(110) NOT NULL, expected INT NOT NULL, observed INT,
    detail VARCHAR(1024) NOT NULL, correct_message BOOLEAN NOT NULL DEFAULT TRUE
) ENGINE=InnoDB;

-- An expected error must come from the right constraint. A savepoint also
-- reverses an invalid statement if a missing constraint unexpectedly allows it.
DROP PROCEDURE IF EXISTS it332_ct_expect_error;
DELIMITER $$
CREATE PROCEDURE it332_ct_expect_error(
    IN p_id VARCHAR(4), IN p_family VARCHAR(24), IN p_case VARCHAR(110),
    IN p_errno INT, IN p_marker VARCHAR(100), IN p_sql TEXT
)
SQL SECURITY INVOKER
BEGIN
    DECLARE actual_errno INT DEFAULT 0;
    DECLARE actual_state CHAR(5) DEFAULT '00000';
    DECLARE actual_message VARCHAR(1024) DEFAULT 'Statement succeeded';
    SET @ct_statement = p_sql;
    PREPARE ct_stmt FROM @ct_statement;
    SAVEPOINT ct_attempt;
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
            GET DIAGNOSTICS CONDITION 1 actual_errno = MYSQL_ERRNO,
                actual_state = RETURNED_SQLSTATE, actual_message = MESSAGE_TEXT;
        EXECUTE ct_stmt;
    END;
    ROLLBACK TO SAVEPOINT ct_attempt;
    RELEASE SAVEPOINT ct_attempt;
    DEALLOCATE PREPARE ct_stmt;
    INSERT INTO it332_ct_results
    VALUES (p_id, p_family, p_case, p_errno, actual_errno,
            CONCAT(actual_state, ' | ', actual_message), LOCATE(p_marker, actual_message) > 0);
END$$
DELIMITER ;

START TRANSACTION;
-- Unique labels allow existing sample rows to coexist with this run.
SET @tag = LEFT(REPLACE(UUID(), '-', ''), 12);
SET @category_name = CONCAT('QA-', @tag);
SET @member_email = CONCAT('m-', @tag, '@example.test');
SET @username = CONCAT('lib-', @tag);
SET @staff_email = CONCAT('s-', @tag, '@example.test');

INSERT INTO Authors (name) VALUES ('Test Author');
SET @a = LAST_INSERT_ID();
INSERT INTO Categories (category_name) VALUES (@category_name);
SET @c = LAST_INSERT_ID();
INSERT INTO Books (title, author_id, genre, category_id) VALUES ('Test Book', @a, 'Fiction', @c);
SET @b = LAST_INSERT_ID();
INSERT INTO Members (name, membership_start_date, email) VALUES ('Test Member', '2026-01-01', @member_email);
SET @m = LAST_INSERT_ID();
INSERT INTO Users (name, username, email, password_hash, user_role)
VALUES ('Test Librarian', @username, @staff_email, SHA2(@tag, 256), 'Librarian');
SET @u = LAST_INSERT_ID();
INSERT INTO Book_Copies (book_id, status, copy_condition) VALUES (@b, 'Checked out', 'Good');
SET @cp = LAST_INSERT_ID();
INSERT INTO Checkouts (member_id, copy_id, checkout_date, due_date, processed_by)
VALUES (@m, @cp, '2026-10-10', '2026-10-24', @u);
SET @co = LAST_INSERT_ID();

-- Find an unused negative key across the parent tables. It can safely serve
-- as an orphan key first and as a new parent key in the final cascade tests.
WITH used_ids AS (
    SELECT author_id AS id FROM Authors UNION SELECT category_id FROM Categories
    UNION SELECT book_id FROM Books UNION SELECT member_id FROM Members
    UNION SELECT user_id FROM Users UNION SELECT copy_id FROM Book_Copies
), candidates AS (
    SELECT -1 AS id UNION ALL SELECT id - 1 FROM used_ids WHERE id BETWEEN -2147483647 AND -1
)
SELECT MAX(candidates.id) INTO @free_id FROM candidates
WHERE NOT EXISTS (SELECT 1 FROM used_ids WHERE used_ids.id = candidates.id);

INSERT INTO it332_ct_results (test_id, family, test_case, expected, observed, detail)
SELECT 'S01', 'Valid data', 'One checkout joins all seven tables', 1, COUNT(*), 'Complete loan chain'
FROM Checkouts AS co JOIN Members AS m ON m.member_id = co.member_id
JOIN Users AS u ON u.user_id = co.processed_by JOIN Book_Copies AS cp ON cp.copy_id = co.copy_id
JOIN Books AS b ON b.book_id = cp.book_id JOIN Authors AS a ON a.author_id = b.author_id
JOIN Categories AS c ON c.category_id = b.category_id
WHERE co.checkout_id = @co AND m.member_id = @m AND u.user_id = @u AND cp.copy_id = @cp
  AND b.book_id = @b AND a.author_id = @a AND c.category_id = @c;

-- Primary keys: duplicate the existing test key, using otherwise valid values.
CALL it332_ct_expect_error('P01', 'Primary key', 'Authors.author_id', 1062, 'PRIMARY',
    'INSERT INTO Authors (author_id, name) '
    'VALUES (@a, ''Second Author'')');
CALL it332_ct_expect_error('P02', 'Primary key', 'Categories.category_id', 1062, 'PRIMARY',
    'INSERT INTO Categories (category_id, category_name) '
    'VALUES (@c, CONCAT(''Extra-'', @tag))');
CALL it332_ct_expect_error('P03', 'Primary key', 'Books.book_id', 1062, 'PRIMARY',
    'INSERT INTO Books (book_id, title, author_id, genre, category_id) '
    'VALUES (@b, ''Another Title'', @a, ''Fiction'', @c)');
CALL it332_ct_expect_error('P04', 'Primary key', 'Members.member_id', 1062, 'PRIMARY',
    'INSERT INTO Members (member_id, name, membership_start_date) '
    'VALUES (@m, ''Another Member'', ''2026-01-01'')');
CALL it332_ct_expect_error('P05', 'Primary key', 'Users.user_id', 1062, 'PRIMARY',
    'INSERT INTO Users (user_id, name, username, email, password_hash, user_role) '
    'VALUES (@u, ''Another User'', CONCAT(''x-'', @tag), CONCAT(''x-'', @staff_email), SHA2(@tag, 256), ''Member'')');
CALL it332_ct_expect_error('P06', 'Primary key', 'Book_Copies.copy_id', 1062, 'PRIMARY',
    'INSERT INTO Book_Copies (copy_id, book_id, status, copy_condition) '
    'VALUES (@cp, @b, ''Available'', ''Good'')');
CALL it332_ct_expect_error('P07', 'Primary key', 'Checkouts.checkout_id', 1062, 'PRIMARY',
    'INSERT INTO Checkouts (checkout_id, member_id, copy_id, checkout_date, due_date, processed_by) '
    'VALUES (@co, @m, @cp, ''2026-10-10'', ''2026-10-24'', @u)');

-- NOT NULL: each statement changes one required non-key column to NULL.
CALL it332_ct_expect_error('N01', 'Not null', 'Authors.name', 1048, 'Column ''name''',
    'UPDATE Authors SET name = NULL WHERE author_id = @a');
CALL it332_ct_expect_error('N02', 'Not null', 'Categories.category_name', 1048, 'Column ''category_name''',
    'UPDATE Categories SET category_name = NULL WHERE category_id = @c');
CALL it332_ct_expect_error('N03', 'Not null', 'Books.title', 1048, 'Column ''title''',
    'UPDATE Books SET title = NULL WHERE book_id = @b');
CALL it332_ct_expect_error('N04', 'Not null', 'Books.author_id', 1048, 'Column ''author_id''',
    'UPDATE Books SET author_id = NULL WHERE book_id = @b');
CALL it332_ct_expect_error('N05', 'Not null', 'Books.genre', 1048, 'Column ''genre''',
    'UPDATE Books SET genre = NULL WHERE book_id = @b');
CALL it332_ct_expect_error('N06', 'Not null', 'Books.category_id', 1048, 'Column ''category_id''',
    'UPDATE Books SET category_id = NULL WHERE book_id = @b');
CALL it332_ct_expect_error('N07', 'Not null', 'Members.name', 1048, 'Column ''name''',
    'UPDATE Members SET name = NULL WHERE member_id = @m');
CALL it332_ct_expect_error('N08', 'Not null', 'Members.membership_start_date', 1048, 'Column ''membership_start_date''',
    'UPDATE Members SET membership_start_date = NULL WHERE member_id = @m');
CALL it332_ct_expect_error('N09', 'Not null', 'Users.name', 1048, 'Column ''name''',
    'UPDATE Users SET name = NULL WHERE user_id = @u');
CALL it332_ct_expect_error('N10', 'Not null', 'Users.username', 1048, 'Column ''username''',
    'UPDATE Users SET username = NULL WHERE user_id = @u');
CALL it332_ct_expect_error('N11', 'Not null', 'Users.email', 1048, 'Column ''email''',
    'UPDATE Users SET email = NULL WHERE user_id = @u');
CALL it332_ct_expect_error('N12', 'Not null', 'Users.password_hash', 1048, 'Column ''password_hash''',
    'UPDATE Users SET password_hash = NULL WHERE user_id = @u');
CALL it332_ct_expect_error('N13', 'Not null', 'Users.user_role', 1048, 'Column ''user_role''',
    'UPDATE Users SET user_role = NULL WHERE user_id = @u');
CALL it332_ct_expect_error('N14', 'Not null', 'Book_Copies.book_id', 1048, 'Column ''book_id''',
    'UPDATE Book_Copies SET book_id = NULL WHERE copy_id = @cp');
CALL it332_ct_expect_error('N15', 'Not null', 'Book_Copies.status', 1048, 'Column ''status''',
    'UPDATE Book_Copies SET status = NULL WHERE copy_id = @cp');
CALL it332_ct_expect_error('N16', 'Not null', 'Book_Copies.copy_condition', 1048, 'Column ''copy_condition''',
    'UPDATE Book_Copies SET copy_condition = NULL WHERE copy_id = @cp');
CALL it332_ct_expect_error('N17', 'Not null', 'Checkouts.member_id', 1048, 'Column ''member_id''',
    'UPDATE Checkouts SET member_id = NULL WHERE checkout_id = @co');
CALL it332_ct_expect_error('N18', 'Not null', 'Checkouts.copy_id', 1048, 'Column ''copy_id''',
    'UPDATE Checkouts SET copy_id = NULL WHERE checkout_id = @co');
CALL it332_ct_expect_error('N19', 'Not null', 'Checkouts.checkout_date', 1048, 'Column ''checkout_date''',
    'UPDATE Checkouts SET checkout_date = NULL WHERE checkout_id = @co');
CALL it332_ct_expect_error('N20', 'Not null', 'Checkouts.due_date', 1048, 'Column ''due_date''',
    'UPDATE Checkouts SET due_date = NULL WHERE checkout_id = @co');
CALL it332_ct_expect_error('N21', 'Not null', 'Checkouts.processed_by', 1048, 'Column ''processed_by''',
    'UPDATE Checkouts SET processed_by = NULL WHERE checkout_id = @co');

-- Unique keys: isolate the target key by keeping the other unique values fresh.
CALL it332_ct_expect_error('U01', 'Unique', 'Categories.category_name', 1062, 'category_name',
    'INSERT INTO Categories (category_name) VALUES (@category_name)');
CALL it332_ct_expect_error('U02', 'Unique', 'Members.email', 1062, '.email',
    'INSERT INTO Members (name, membership_start_date, email) '
    'VALUES (''Second Member'', ''2026-01-02'', @member_email)');
CALL it332_ct_expect_error('U03', 'Unique', 'Users.username', 1062, 'username',
    'INSERT INTO Users (name, username, email, password_hash, user_role) '
    'VALUES (''Second User'', @username, CONCAT(''x-'', @staff_email), SHA2(@tag, 256), ''Member'')');
CALL it332_ct_expect_error('U04', 'Unique', 'Users.email', 1062, '.email',
    'INSERT INTO Users (name, username, email, password_hash, user_role) '
    'VALUES (''Second User'', CONCAT(''x-'', @username), @staff_email, SHA2(@tag, 256), ''Member'')');

-- Foreign keys: the new child reference points at a parent key that does not exist.
CALL it332_ct_expect_error('F01', 'Foreign key', 'Books.author_id', 1452, '`fk_books_author`',
    'INSERT INTO Books (title, author_id, genre, category_id) '
    'VALUES (''Missing Author'', @free_id, ''Fiction'', @c)');
CALL it332_ct_expect_error('F02', 'Foreign key', 'Books.category_id', 1452, '`fk_books_category`',
    'UPDATE Books SET category_id = @free_id WHERE book_id = @b');
CALL it332_ct_expect_error('F03', 'Foreign key', 'Book_Copies.book_id', 1452, '`fk_copy_book`',
    'UPDATE Book_Copies SET book_id = @free_id WHERE copy_id = @cp');
CALL it332_ct_expect_error('F04', 'Foreign key', 'Checkouts.member_id', 1452, '`fk_mem`',
    'UPDATE Checkouts SET member_id = @free_id WHERE checkout_id = @co');
CALL it332_ct_expect_error('F05', 'Foreign key', 'Checkouts.copy_id', 1452, '`fk_copy`',
    'UPDATE Checkouts SET copy_id = @free_id WHERE checkout_id = @co');
CALL it332_ct_expect_error('F06', 'Foreign key', 'Checkouts.processed_by', 1452, '`fk_checkout_user`',
    'UPDATE Checkouts SET processed_by = @free_id WHERE checkout_id = @co');

-- Every parent has a live child. RESTRICT must deny deletion of that parent.
CALL it332_ct_expect_error('R01', 'Delete restrict', 'Authors protected by fk_books_author', 1451, '`fk_books_author`',
    'DELETE FROM Authors WHERE author_id = @a');
CALL it332_ct_expect_error('R02', 'Delete restrict', 'Categories protected by fk_books_category', 1451, '`fk_books_category`',
    'DELETE FROM Categories WHERE category_id = @c');
CALL it332_ct_expect_error('R03', 'Delete restrict', 'Books protected by fk_copy_book', 1451, '`fk_copy_book`',
    'DELETE FROM Books WHERE book_id = @b');
CALL it332_ct_expect_error('R04', 'Delete restrict', 'Members protected by fk_mem', 1451, '`fk_mem`',
    'DELETE FROM Members WHERE member_id = @m');
CALL it332_ct_expect_error('R05', 'Delete restrict', 'Book_Copies protected by fk_copy', 1451, '`fk_copy`',
    'DELETE FROM Book_Copies WHERE copy_id = @cp');
CALL it332_ct_expect_error('R06', 'Delete restrict', 'Users protected by fk_checkout_user', 1451, '`fk_checkout_user`',
    'DELETE FROM Users WHERE user_id = @u');

-- Date checks: change one date at a time and verify the named CHECK.
CALL it332_ct_expect_error('C01', 'Check', 'ck_due: due before checkout', 3819, 'ck_due',
    'UPDATE Checkouts SET due_date = DATE_SUB(checkout_date, INTERVAL 1 DAY) '
    'WHERE checkout_id = @co');
CALL it332_ct_expect_error('C02', 'Check', 'ck_return: return before checkout', 3819, 'ck_return',
    'UPDATE Checkouts SET return_date = DATE_SUB(checkout_date, INTERVAL 1 DAY) '
    'WHERE checkout_id = @co');

-- Missing required value under strict SQL mode. This differs from explicit NULL.
CALL it332_ct_expect_error('D02', 'Default behavior', 'Book_Copies.status omitted', 1364, 'Field ''status''',
    'INSERT INTO Book_Copies (book_id, copy_condition) VALUES (@b, ''Good'')');

-- Optional UNIQUE email: two members may each have NULL; their IDs stay distinct.
INSERT INTO Members (name, membership_start_date) VALUES ('No email A', '2026-01-03');
SET @anon1 = LAST_INSERT_ID();
INSERT INTO Members (name, membership_start_date) VALUES ('No email B', '2026-01-04');
SET @anon2 = LAST_INSERT_ID();
INSERT INTO it332_ct_results (test_id, family, test_case, expected, observed, detail)
SELECT 'U05', 'Unique', 'Members.email permits multiple NULLs', 2, COUNT(*), 'Members with NULL email'
FROM Members WHERE member_id IN (@anon1, @anon2) AND email IS NULL;

-- No explicit DEFAULT clause appears in the seven project CREATE TABLEs.
-- Test what MySQL stores when all eight nullable columns are omitted.
INSERT INTO it332_ct_results (test_id, family, test_case, expected, observed, detail)
SELECT 'D01', 'Default behavior', 'Eight omitted nullable fields', 8,
       (SELECT birth_year IS NULL FROM Authors WHERE author_id = @a) +
       (SELECT description IS NULL FROM Categories WHERE category_id = @c) +
       (SELECT publication_year IS NULL FROM Books WHERE book_id = @b) +
       (SELECT (address IS NULL) + (email IS NULL) + (phone IS NULL) FROM Members WHERE member_id = @anon1) +
       (SELECT shelf_location IS NULL FROM Book_Copies WHERE copy_id = @cp) +
       (SELECT return_date IS NULL FROM Checkouts WHERE checkout_id = @co),
       'Omitted fields read back as SQL NULL';

INSERT INTO it332_ct_results (test_id, family, test_case, expected, observed, detail)
SELECT 'C03', 'Check', 'Open loan permits NULL return_date', 1, COUNT(*), 'Open checkout found'
FROM Checkouts WHERE checkout_id = @co AND return_date IS NULL;
UPDATE Checkouts SET due_date = checkout_date, return_date = checkout_date WHERE checkout_id = @co;
INSERT INTO it332_ct_results (test_id, family, test_case, expected, observed, detail)
SELECT 'C04', 'Check', 'Same-day due and return accepted', 1, COUNT(*), 'Both dates equal checkout_date'
FROM Checkouts WHERE checkout_id = @co AND due_date = checkout_date AND return_date = checkout_date;
UPDATE Checkouts SET return_date = DATE_ADD(due_date, INTERVAL 1 DAY) WHERE checkout_id = @co;
INSERT INTO it332_ct_results (test_id, family, test_case, expected, observed, detail)
SELECT 'C05', 'Check', 'A late return can be recorded', 1, COUNT(*), 'Return date later than due date'
FROM Checkouts WHERE checkout_id = @co AND return_date > due_date;

-- Update the six parent keys, then read each foreign key at the affected child.
UPDATE Authors      SET author_id   = @free_id WHERE author_id   = @a;
UPDATE Categories   SET category_id = @free_id WHERE category_id = @c;
UPDATE Books        SET book_id     = @free_id WHERE book_id     = @b;
UPDATE Members      SET member_id   = @free_id WHERE member_id   = @m;
UPDATE Book_Copies  SET copy_id     = @free_id WHERE copy_id     = @cp;
UPDATE Users        SET user_id     = @free_id WHERE user_id     = @u;
INSERT INTO it332_ct_results (test_id, family, test_case, expected, observed, detail)
SELECT 'A01','Update cascade','Books.author_id',1,COUNT(*),'Child matches updated Authors key'
  FROM Books WHERE book_id = @free_id AND author_id = @free_id
UNION ALL SELECT 'A02','Update cascade','Books.category_id',1,COUNT(*),'Child matches updated Categories key'
  FROM Books WHERE book_id = @free_id AND category_id = @free_id
UNION ALL SELECT 'A03','Update cascade','Book_Copies.book_id',1,COUNT(*),'Child matches updated Books key'
  FROM Book_Copies WHERE copy_id = @free_id AND book_id = @free_id
UNION ALL SELECT 'A04','Update cascade','Checkouts.member_id',1,COUNT(*),'Child matches updated Members key'
  FROM Checkouts WHERE checkout_id = @co AND member_id = @free_id
UNION ALL SELECT 'A05','Update cascade','Checkouts.copy_id',1,COUNT(*),'Child matches updated Book_Copies key'
  FROM Checkouts WHERE checkout_id = @co AND copy_id = @free_id
UNION ALL SELECT 'A06','Update cascade','Checkouts.processed_by',1,COUNT(*),'Child matches updated Users key'
  FROM Checkouts WHERE checkout_id = @co AND processed_by = @free_id;

-- On a rejection, expected/observed are native MySQL error numbers. On an
-- accepted operation they are row or field counts. Every marker must also match.
SELECT test_id, family, test_case, expected, observed,
       IF(observed = expected AND correct_message, 'PASS', 'FAIL') AS verdict, detail
FROM it332_ct_results ORDER BY FIELD(LEFT(test_id,1),'S','P','N','U','F','R','A','C','D'), test_id;
SELECT COUNT(*) AS tests_run,
       SUM(IF(observed = expected AND correct_message, 1, 0)) AS passed,
       SUM(IF(observed = expected AND correct_message, 0, 1)) AS failed
FROM it332_ct_results;

ROLLBACK;
SELECT (SELECT COUNT(*) FROM Authors WHERE author_id IN (@a, @free_id)) +
       (SELECT COUNT(*) FROM Categories WHERE category_id IN (@c, @free_id)) +
       (SELECT COUNT(*) FROM Books WHERE book_id IN (@b, @free_id)) +
       (SELECT COUNT(*) FROM Members WHERE member_id IN (@m, @free_id, @anon1, @anon2)) +
       (SELECT COUNT(*) FROM Users WHERE user_id IN (@u, @free_id)) +
       (SELECT COUNT(*) FROM Book_Copies WHERE copy_id IN (@cp, @free_id)) +
       (SELECT COUNT(*) FROM Checkouts WHERE checkout_id = @co) AS fixture_rows_after_rollback;
DROP TEMPORARY TABLE it332_ct_results;
DROP PROCEDURE it332_ct_expect_error;
SET SESSION foreign_key_checks = @ct_old_fk;
SET SESSION unique_checks = @ct_old_unique;
SET SESSION sql_mode = @ct_old_mode;
