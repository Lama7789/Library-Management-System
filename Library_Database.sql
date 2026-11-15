-- 1. AUTHORS

CREATE TABLE Authors (
    author_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    birth_year SMALLINT NULL
) ENGINE=InnoDB;

-- 2. CATEGORIES

CREATE TABLE Categories (
    category_id INT AUTO_INCREMENT PRIMARY KEY,
    category_name VARCHAR(100) NOT NULL UNIQUE,
    description VARCHAR(255) NULL
) ENGINE=InnoDB;

-- 3. BOOKS

CREATE TABLE Books (
    book_id INT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(200) NOT NULL,
    author_id INT NOT NULL,
    genre VARCHAR(60) NOT NULL,
    publication_year SMALLINT NULL,
    category_id INT NOT NULL,

    CONSTRAINT fk_books_author
        FOREIGN KEY (author_id)
        REFERENCES Authors(author_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE,

    CONSTRAINT fk_books_category
        FOREIGN KEY (category_id)
        REFERENCES Categories(category_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 4. MEMBERS

CREATE TABLE Members (
    member_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    address VARCHAR(200) NULL,
    membership_start_date DATE NOT NULL,
    email VARCHAR(100) UNIQUE,
    phone VARCHAR(20) NULL
) ENGINE=InnoDB;

-- 5. USERS

CREATE TABLE Users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    username VARCHAR(50) NOT NULL UNIQUE,
    email VARCHAR(100) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    user_role VARCHAR(20) NOT NULL
) ENGINE=InnoDB;

-- 6. BOOK COPIES

CREATE TABLE Book_Copies (
    copy_id INT AUTO_INCREMENT PRIMARY KEY,
    book_id INT NOT NULL,
    status VARCHAR(20) NOT NULL,
    copy_condition VARCHAR(30) NOT NULL,
    shelf_location VARCHAR(50) NULL,

    CONSTRAINT fk_copy_book
        FOREIGN KEY (book_id)
        REFERENCES Books(book_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 7. CHECKOUTS

CREATE TABLE Checkouts (
    checkout_id INT AUTO_INCREMENT PRIMARY KEY,
    member_id INT NOT NULL,
    copy_id INT NOT NULL,
    checkout_date DATE NOT NULL,
    due_date DATE NOT NULL,
    return_date DATE NULL,
    processed_by INT NOT NULL,

    CONSTRAINT fk_mem
        FOREIGN KEY (member_id)
        REFERENCES Members(member_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE,

    CONSTRAINT fk_copy
        FOREIGN KEY (copy_id)
        REFERENCES Book_Copies(copy_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE,

    CONSTRAINT fk_checkout_user
        FOREIGN KEY (processed_by)
        REFERENCES Users(user_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE,

    CONSTRAINT ck_due
        CHECK (due_date >= checkout_date),

    CONSTRAINT ck_return
        CHECK (
            return_date IS NULL
            OR return_date >= checkout_date
        )
) ENGINE=InnoDB;

-- CHECK TABLES

SHOW TABLES;

-- DISPLAY TABLE STRUCTURES

DESCRIBE Authors;
DESCRIBE Categories;
DESCRIBE Books;
DESCRIBE Members;
DESCRIBE Users;
DESCRIBE Book_Copies;
DESCRIBE Checkouts;

— END OF DATABASE SCHEMA
