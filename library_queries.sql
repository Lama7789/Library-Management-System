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
