
Function FN_LETTER_GRADE compiled


Function FN_STUDENT_NAME compiled


Function FN_SEATS_LEFT compiled


Function FN_STUDENT_AVERAGE compiled


Function FN_CAN_ENROLL compiled


COURSE_COD SEATS_LEFT
---------- ----------
CS101              26
CS201              22
CS202              16
CS301              24
CS302              29
CS401              22
CS402              26
CS403              24
CS404              27
CS501              18
MATH101            36
MATH201            31
BUS101             37
PSY101             43
ENG101             32

15 rows selected. 


ENROLLMENT_ID      SCORE LETTER_GRADE
------------- ---------- ------------
            1       92.5 A           
            2         88 B           
            3                        
            4       82.5 B           
            5         80 B           
            6       90.5 A           
            7                        
            9       85.5 B           
           10         95 A           

9 rows selected. 


STUDENT_ID STUDENT_NAME         AVERAGE_SCORE
---------- -------------------- -------------
      1001 Alice Johnson                 88.5
      1002 Bob Smith                    83.67
      1003 Carol White                   86.5
      1004 David Green                  79.75
      1005 Emma Davis                   94.17
      1006 Frank Miller                 82.83
      1007 Grace Wilson                    90
      1008 Henry Moore                  77.67
      1009 Ivy Taylor                    89.5
      1010 Jack Anderson                     

10 rows selected. 


STUDENT_ID COURSE_COD CAN_ENROLL            
---------- ---------- ----------------------
      1001 CS101      ALREADY ENROLLED      
      1001 CS501      OK                    
      1001 ENG101     OK                    
      1016 CS101      OK                    
      1016 CS501      GPA TOO LOW           
      1016 ENG101     OK                    

6 rows selected. 

