

&#x20;**Names: SHEJA SANDRA**



**ID:29549**



**COURSE:PL/SQL ASSIGNMENT 5**

The assignment 5 is basically containing  files which are

&#x20;01\_setup\_and\_baseline.sql 

&#x20;02\_reg\_constants\_pkg.sql 

&#x20;03\_reg\_util\_pkg.sql 

&#x20;04\_registrar\_pkg.sql 

&#x20;05\_report\_pkg.sql  

&#x20;06\_integration\_test.sql 

&#x20;07\_package\_management.sql 

&#x20;README.md

&#x20;29549\_sheja\_sandra\_assignment5.pdf



1\)**How the .sql files were done**



The database environment I used is oracle sql developer and I had created a schema called lecturer  in a database called XEPDB1 so I connected to the lecturer schema

and the i started writing the codes for each and every question and run one question at a time i made sure i included the comments to show what each question was 

I then run each code after writing it using run script and checked the output to see if it matched what i was asked.



b)RUN SCRIPT to get the output this involves selecting the whole query you want and click run script or f5 and to know where it ends look for the sign/



2\)**How the 29549\_sheja\_sandra\_assignment5.pdf report was done**



After running each sql and pl/sql code i took a screenshot of the code and output and put them in the  pdf document and few explanations  and  i included test table in Phase 5 so if you open the pdf that is what will be there.





&#x20; **README Questions**



**question 1: explain why this package has no body, and what would have to be recompiled if the tuition rate changed next year.**

This is because it exclusively holds public constants. It does not include any functions or procedures that necessitate implementation. The values are defined and assigned directly within the package specification.

If the tuition rate changes next year, I would update the c\_tuition\_per\_credit constant in the package specification and recompile reg\_constants\_pkg. 

**question 2: explain when the initialization section runs, and what you observed when you called the package a second time in the same session and then again in a new session.**

Initiaisation run when it was first used in a session,for the second time it did not run but when it was in another new session  it run because it was in a new package

**question 3: after the ROLLBACK, run print\_session\_summary again (before reset\_session). Explain why the counters did or did not go back to their earlier values**

They did not because the package variables stay in memory during rollback and rollback doesn't reset the packages

**question 4: explain why changing a package body does not force the objects that call the package to be recompiled, while changing its specification can.**

A package specification contains the procedures ,functions,parameters etc which are used when going to call a package so it can recompile while for the package body it doesn't recompile because calling depends on specification only



**lessons learnt**

* i learnt that most packages contain two parts the package specification and package body
* it contains public and private elements,the public can be called from the outside while private cannot



* Two functions with the same name and one NUMBER parameter would not work because Oracle would not be able to distinguish which function to execute. Their signatures would be identical.

