SET SERVEROUTPUT ON;

DECLARE
    v_num1    NUMBER;
    v_num2    NUMBER;
    v_product NUMBER;
BEGIN
    -- Prompt the user for input using substitution variables
    v_num1 := &Enter_First_Number;
    v_num2 := &Enter_Second_Number;
    
    -- Calculate the product
    v_product := v_num1 * v_num2;
    
    -- Output the result to the DBMS Output window
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('First Number:  ' || v_num1);
    DBMS_OUTPUT.PUT_LINE('Second Number: ' || v_num2);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('The Product is: ' || v_product);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
END;
/