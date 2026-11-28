-- 1. Select the database
USE Library_Database;

-- 2. Create user roles
CREATE ROLE IF NOT EXISTS
    'library_admin',
    'librarian_role',
    'member_role';

-- 3. Admin permissions (Full Access)
GRANT ALL PRIVILEGES
ON Library_Database.*
TO 'library_admin';

-- 4. Librarian permissions
GRANT SELECT, INSERT, UPDATE
ON Library_Database.Books
TO 'librarian_role';

GRANT SELECT, INSERT, UPDATE
ON Library_Database.Book_Copies
TO 'librarian_role';

GRANT SELECT, INSERT, UPDATE
ON Library_Database.Checkouts
TO 'librarian_role';

GRANT SELECT
ON Library_Database.Members
TO 'librarian_role';

-- 5. Member permissions (View Only)
GRANT SELECT
ON Library_Database.Books
TO 'member_role';

GRANT SELECT
ON Library_Database.Book_Copies
TO 'member_role';

-- 6. Create users
CREATE USER 'admin_user'@'localhost'
IDENTIFIED BY 'Admin123!';

CREATE USER 'librarian_user'@'localhost'
IDENTIFIED BY 'Librarian123!';

CREATE USER 'member_user'@'localhost'
IDENTIFIED BY 'Member123!';

-- 7. Assign roles to users
GRANT 'library_admin' TO 'admin_user'@'localhost';

GRANT 'librarian_role' TO 'librarian_user'@'localhost';

GRANT 'member_role' TO 'member_user'@'localhost';

-- 8. Set default roles
SET DEFAULT ROLE 'library_admin'
TO 'admin_user'@'localhost';

SET DEFAULT ROLE 'librarian_role'
TO 'librarian_user'@'localhost';

SET DEFAULT ROLE 'member_role'
TO 'member_user'@'localhost';

-- 9. Revoke permission example
REVOKE UPDATE
ON Library_Database.Books
FROM 'librarian_role';

-- 10. Check user permissions
SHOW GRANTS FOR 'library_admin';

SHOW GRANTS FOR 'librarian_role';

SHOW GRANTS FOR 'member_role';
