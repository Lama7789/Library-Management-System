-- Query 11: Loan Status of Every Checkout (4-Table JOIN + CASE)
SELECT c.checkout_id, m.name AS member_name, b.title,
       CASE
           WHEN c.return_date IS NOT NULL THEN 'Returned'
           WHEN c.due_date < '2026-12-07' THEN 'Overdue'
           ELSE 'On time'
       END AS loan_status
FROM Checkouts c
JOIN Members m ON c.member_id = m.member_id
JOIN Book_Copies bc ON c.copy_id = bc.copy_id
JOIN Books b ON bc.book_id = b.book_id;

-- Query 12: Members with Two or More Checkouts (CTE + JOIN + HAVING + RANK)
WITH member_loans AS (
    SELECT m.member_id,
           m.name,
           COUNT(c.checkout_id) AS total_checkouts,
           SUM(CASE WHEN c.return_date IS NULL THEN 1 ELSE 0 END) AS open_loans,
           ROUND(AVG(DATEDIFF(c.return_date, c.checkout_date)), 1) AS avg_loan_days,
           MAX(c.checkout_date) AS last_checkout
    FROM Members m
    JOIN Checkouts c ON m.member_id = c.member_id
    GROUP BY m.member_id, m.name
    HAVING COUNT(c.checkout_id) >= 2
)
SELECT ml.member_id, ml.name, ml.total_checkouts, ml.open_loans,
       ml.avg_loan_days, ml.last_checkout,
       RANK() OVER (ORDER BY ml.total_checkouts DESC, ml.open_loans DESC) AS activity_rank,
       ROUND(100 * ml.total_checkouts / (SELECT COUNT(*) FROM Checkouts), 1) AS pct_of_all_checkouts
FROM member_loans ml
ORDER BY activity_rank, ml.name;

-- Query 13: Members Who Never Borrowed a Book (CTE + LEFT JOIN + COALESCE)
WITH CheckoutCounts AS (
    SELECT member_id, COUNT(*) AS total_checkouts
    FROM Checkouts
    GROUP BY member_id
)
SELECT m.member_id,
       m.name,
       COALESCE(cc.total_checkouts, 0) AS total_checkouts
FROM Members m
LEFT JOIN CheckoutCounts cc ON m.member_id = cc.member_id
WHERE COALESCE(cc.total_checkouts, 0) = 0
ORDER BY m.member_id;

-- Query 14: Members Who Live in the Same City (Self Join + CTE + Window Function)
WITH CityGroups AS (
    SELECT member_id,
           name,
           address,
           COUNT(*) OVER (PARTITION BY address) AS members_in_city
    FROM Members
)
SELECT m1.name AS member1,
       m2.name AS member2,
       m1.address AS city,
       m1.members_in_city
FROM CityGroups m1
JOIN CityGroups m2
  ON m1.address = m2.address
 AND m1.member_id < m2.member_id
WHERE m1.members_in_city > 1
ORDER BY m1.address, m1.name;

-- Query 15: Members Above Average Loan Length (AVG + HAVING + Subquery)
SELECT m.member_id, m.name,
       ROUND(AVG(DATEDIFF(c.return_date, c.checkout_date)), 1) AS avg_loan_days
FROM Members m
JOIN Checkouts c ON m.member_id = c.member_id
WHERE c.return_date IS NOT NULL
GROUP BY m.member_id, m.name
HAVING AVG(DATEDIFF(c.return_date, c.checkout_date)) > (
    SELECT AVG(DATEDIFF(return_date, checkout_date))
    FROM Checkouts
    WHERE return_date IS NOT NULL
);

-- Query 16: Latest Checkout of Each Member (Correlated Subquery + MAX)
SELECT m.name, c.checkout_id, c.checkout_date
FROM Members m
JOIN Checkouts c ON m.member_id = c.member_id
WHERE c.checkout_date = (
    SELECT MAX(c2.checkout_date)
    FROM Checkouts c2
    WHERE c2.member_id = m.member_id
);

-- Query 17: Members with No Overdue Books (NOT EXISTS)
SELECT m.member_id, m.name
FROM Members m
WHERE NOT EXISTS (
    SELECT 1
    FROM Checkouts c
    WHERE c.member_id = m.member_id
      AND c.return_date IS NULL
      AND c.due_date < '2026-12-07'
);

-- Query 18: Total Overdue Days per Member (CTE + SUM/MAX + CASE severity + RANK)
WITH overdue AS (
    SELECT m.member_id, m.name, c.checkout_id,
           DATEDIFF('2026-12-07', c.due_date) AS days_overdue
    FROM Members m
    JOIN Checkouts c ON m.member_id = c.member_id
    WHERE c.return_date IS NULL
      AND c.due_date < '2026-12-07'
)
SELECT member_id, name,
       COUNT(*) AS overdue_loans,
       SUM(days_overdue) AS total_overdue_days,
       MAX(days_overdue) AS worst_case_days,
       CASE
           WHEN SUM(days_overdue) >= 30 THEN 'Severe'
           WHEN SUM(days_overdue) >= 10 THEN 'Moderate'
           ELSE 'Mild'
       END AS severity,
       RANK() OVER (ORDER BY SUM(days_overdue) DESC) AS overdue_rank
FROM overdue
GROUP BY member_id, name
ORDER BY overdue_rank;

-- Query 19: Members Who Borrowed a Poetry Book (Correlated EXISTS)
SELECT m.member_id, m.name,
       (SELECT COUNT(DISTINCT b2.category_id)
        FROM Checkouts c2
        JOIN Book_Copies bc2 ON c2.copy_id = bc2.copy_id
        JOIN Books b2 ON bc2.book_id = b2.book_id
        WHERE c2.member_id = m.member_id) AS categories_borrowed
FROM Members m
WHERE EXISTS (
    SELECT 1
    FROM Checkouts c
    JOIN Book_Copies bc ON c.copy_id = bc.copy_id
    JOIN Books b ON bc.book_id = b.book_id
    JOIN Categories cat ON b.category_id = cat.category_id
    WHERE c.member_id = m.member_id
      AND cat.category_name = 'Poetry'
);

-- Query 20: DELETE Old Returned Checkouts via View (DELETE FROM VIEW + IN)
DELETE FROM v_returned_checkouts
WHERE return_date < '2026-10-15'
  AND member_id IN (
      SELECT member_id FROM Members WHERE membership_start_date < '2025-01-01'
  );

SELECT checkout_id, member_id, return_date
FROM Checkouts
ORDER BY checkout_id;

-- Query 21: Never Borrowed Copies
-- Displays book copies that have never been borrowed, their total copies, and suggested action.

SELECT bc.copy_id, bc.book_id, b.title, cat.category_name,
       bc.status, bc.shelf_location,
       (SELECT COUNT(*)
        FROM Book_Copies x
        WHERE x.book_id = bc.book_id) AS total_copies_of_book,
       CASE
           WHEN bc.status = 'damaged' THEN 'Candidate for removal'
           ELSE 'Re-shelve / promote'
       END AS suggested_action
FROM Book_Copies bc
LEFT JOIN Checkouts c ON c.copy_id = bc.copy_id
JOIN Books b ON bc.book_id = b.book_id
JOIN Categories cat ON b.category_id = cat.category_id
WHERE c.checkout_id IS NULL
ORDER BY bc.copy_id;


-- Query 22: Multiple Book Copies
-- Counts available and borrowed copies and ranks books by total copies.

WITH copy_summary AS (
    SELECT book_id, title, author_id,
           COUNT(copy_id) AS copies_count,
           SUM(CASE WHEN status = 'available' THEN 1 ELSE 0 END) AS available_copies,
           SUM(CASE WHEN status = 'borrowed' THEN 1 ELSE 0 END) AS borrowed_copies
    FROM Books NATURAL JOIN Book_Copies
    GROUP BY book_id, title, author_id
    HAVING COUNT(copy_id) > 1
)
SELECT cs.book_id, cs.title, a.name AS author_name,
       cs.copies_count, cs.available_copies, cs.borrowed_copies,
       ROUND(100.0 * cs.available_copies / cs.copies_count, 1) AS pct_available,
       DENSE_RANK() OVER (ORDER BY cs.copies_count DESC) AS copies_rank
FROM copy_summary cs
JOIN Authors a ON cs.author_id = a.author_id
ORDER BY copies_rank, cs.title;


-- Query 23: Open Loans Details
-- Displays unreturned loans, overdue days, loan status, and loan order for each member.

SELECT c.checkout_id,
       m.name AS member_name,
       b.title,
       bc.shelf_location,
       u.name AS processed_by_staff,
       c.due_date,
       GREATEST(DATEDIFF('2026-12-07', c.due_date), 0) AS days_overdue,
       CASE
           WHEN c.due_date < '2026-12-07' THEN 'Overdue'
           WHEN c.due_date <= DATE_ADD('2026-12-07', INTERVAL 7 DAY) THEN 'Due soon'
           ELSE 'On track'
       END AS loan_state,
       COUNT(*) OVER (PARTITION BY m.member_id) AS member_open_loans,
       ROW_NUMBER() OVER (
           PARTITION BY m.member_id
           ORDER BY c.due_date
       ) AS loan_order
FROM Checkouts c
JOIN Members m ON c.member_id = m.member_id
JOIN Book_Copies bc ON c.copy_id = bc.copy_id
JOIN Books b ON bc.book_id = b.book_id
JOIN Users u ON c.processed_by = u.user_id
WHERE c.return_date IS NULL
ORDER BY c.due_date, c.checkout_id;


-- Query 24: Librarians Who Processed More Checkouts than the Librarian Average
-- Compares each librarian's checkout count with the average librarian workload.

WITH Librarian_load AS (
    SELECT l.user_id,
           l.name,
           COUNT(c.checkout_id) AS processed_count,
           SUM(CASE WHEN c.return_date IS NULL THEN 1 ELSE 0 END) AS open_loans
    FROM Librarians l
    LEFT JOIN Checkouts c ON c.processed_by = l.user_id
    GROUP BY l.user_id, l.name
)
SELECT user_id, name, processed_count, open_loans,
       (SELECT ROUND(AVG(processed_count), 1)
        FROM Librarian_load) AS librarian_avg,
       ROUND(100 * processed_count /
             (SELECT COUNT(*) FROM Checkouts), 1) AS pct_of_all_checkouts
FROM Librarian_load
WHERE processed_count > (
    SELECT AVG(processed_count)
    FROM Librarian_load
)
ORDER BY processed_count DESC;


-- Query 25: Fully Borrowed Books
-- Displays books whose copies are all currently borrowed.

SELECT b.book_id, b.title
FROM Books b
WHERE EXISTS (
    SELECT 1
    FROM Book_Copies bc
    WHERE bc.book_id = b.book_id
)
AND NOT EXISTS (
    SELECT 1
    FROM Book_Copies bc
    WHERE bc.book_id = b.book_id
      AND bc.status <> 'borrowed'
);


-- Query 26: Top Checkout Categories
-- Counts checkouts for each category and selects categories with a significant checkout count.

SELECT cat.category_name,
       COUNT(c.checkout_id) AS total_checkouts
FROM Checkouts c
JOIN Book_Copies bc ON c.copy_id = bc.copy_id
JOIN Books b ON bc.book_id = b.book_id
JOIN Categories cat ON b.category_id = cat.category_id
GROUP BY cat.category_id, cat.category_name
HAVING COUNT(c.checkout_id) > 0.1 * (
    SELECT COUNT(*) FROM Checkouts
)
ORDER BY total_checkouts DESC;


-- Query 27: Copies by Status for Every Book
-- Displays each book's copies by status and the percentage of copies per book.

SELECT b.book_id, b.title, s.status,
       COUNT(bc.copy_id) AS copies,
       COALESCE(
           ROUND(
               100.0 * COUNT(bc.copy_id) /
               NULLIF(SUM(COUNT(bc.copy_id)) OVER (PARTITION BY b.book_id), 0),
               0
           ), 0
       ) AS pct_of_book_copies
FROM Books b
CROSS JOIN (SELECT DISTINCT status FROM Book_Copies) s
LEFT JOIN Book_Copies bc
    ON bc.book_id = b.book_id
    AND bc.status = s.status
GROUP BY b.book_id, b.title, s.status
ORDER BY b.book_id, s.status;


-- Query 28: Most Borrowed Book
-- Finds the book or books with the highest number of checkouts.

SELECT b.book_id, b.title,
       COUNT(c.checkout_id) AS times_borrowed
FROM Books b
JOIN Book_Copies bc ON b.book_id = bc.book_id
JOIN Checkouts c ON c.copy_id = bc.copy_id
GROUP BY b.book_id, b.title
HAVING COUNT(c.checkout_id) >= ALL (
    SELECT COUNT(c2.checkout_id)
    FROM Book_Copies bc2
    JOIN Checkouts c2 ON c2.copy_id = bc2.copy_id
    GROUP BY bc2.book_id
)
ORDER BY b.book_id;


-- Query 29: Archive Old Copies
-- Moves copies of books published before 1980 to the archive shelf.

UPDATE Book_Copies
SET shelf_location = 'Archive'
WHERE book_id IN (
    SELECT book_id
    FROM Books
    WHERE publication_year < 1980
);

SELECT copy_id, book_id, status, shelf_location
FROM Book_Copies
WHERE shelf_location = 'Archive';


-- Query 30: Delete Damaged Copies
-- Deletes damaged copies that are not associated with any checkout.

DELETE FROM Book_Copies
WHERE status = 'damaged'
AND copy_id NOT IN (
    SELECT copy_id
    FROM Checkouts
);

SELECT copy_id, book_id, status
FROM Book_Copies
ORDER BY copy_id;


-- Query 32: Extend Due Date for Open Checkouts of Buraydah Members via View
UPDATE v_open_checkouts
SET due_date = DATE_ADD(due_date, INTERVAL 7 DAY)
WHERE member_id IN (
    SELECT member_id
    FROM Members
    WHERE address = 'Buraydah'
);

SELECT checkout_id, member_id, copy_id, checkout_date, due_date, return_date
FROM v_open_checkouts
WHERE member_id IN (
    SELECT member_id
    FROM Members
    WHERE address = 'Buraydah'
);
