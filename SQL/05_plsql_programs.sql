
====================================================
PROJECT: RWANDA LIBRARY LINK
PROJECT TITLE: A CENTRALIZED INTER-LIBRARY RESOURCE
               SHARING SYSTEM

STUDENT NAME: NIYOYITA Larissa Daniella
STUDENT ID:   29556

COURSE PROJECT: DATABASE DEVELOPMENT
====================================================



/*
====================================================
PROJECT: RWANDA LIBRARY LINK
PROJECT TITLE: A CENTRALIZED INTER-LIBRARY RESOURCE
               SHARING SYSTEM

STUDENT NAME: NIYOYITA Larissa Daniella
STUDENT ID:   29556

COURSE PROJECT: DATABASE DEVELOPMENT
====================================================
*/

-- ================================================
-- 1. FUNCTION: CLASSIFY_BOOK_RATING
-- Purpose: Classifies books according to their
-- average ratings.
-- ================================================

CREATE OR REPLACE FUNCTION CLASSIFY_BOOK_RATING (
    p_rating NUMBER
)
RETURN VARCHAR2
IS
BEGIN
    IF p_rating IS NULL THEN
        RETURN 'Not Rated';
    ELSIF p_rating >= 4 THEN
        RETURN 'Highly Rated';
    ELSIF p_rating >= 3 THEN
        RETURN 'Moderately Rated';
    ELSE
        RETURN 'Low Rated';
    END IF;
END;
/

-- ================================================
-- 2. PROCEDURE: DISPLAY_TOP_BOOKS
-- Purpose: Displays the 10 highest-rated books
-- and their rating categories.
-- ================================================

CREATE OR REPLACE PROCEDURE DISPLAY_TOP_BOOKS
IS
    CURSOR book_cursor IS
        SELECT title, average_rating
        FROM BOOKS
        WHERE average_rating IS NOT NULL
        ORDER BY average_rating DESC
        FETCH FIRST 10 ROWS ONLY;
BEGIN
    FOR book_rec IN book_cursor
    LOOP
        DBMS_OUTPUT.PUT_LINE(
            'Book: ' || book_rec.title ||
            ' | Rating: ' || book_rec.average_rating ||
            ' | Category: ' ||
            CLASSIFY_BOOK_RATING(book_rec.average_rating)
        );
    END LOOP;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/
