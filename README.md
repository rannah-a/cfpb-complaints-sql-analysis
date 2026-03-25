# cfpb-complaints-sql-analysis
CFPB Consumer Complaints: Unresolved Case Analysis

SQL pipeline analyzing 3.1M CFPB consumer complaints to identify firm-level, product-level, and geographic patterns in unresolved and persistently open cases.

**Research Question**
Which companies have the highest share of unresolved consumer complaints, and how does resolution quality vary by product and response behavior?

**Tools**
SQL (SQLite), Tableau Public

**Pipeline Structure**
Phase 1: Raw data validation and exploration.
Phase 2: Date normalization, missingness audit, and response quality cross-tabs. 
Phase 3: Unresolved flag engineering, including a 90-day persistence severity flag. 
Phase 4: Company name standardization via manual mapping table and final analysis view construction. 
Phase 5: Output tables for firm-level, product-level, and geographic analysis.

**Dashboard**
The full Tableau dashboard is published at: https://public.tableau.com/views/CFPBConsumerComplaintsUnresolvedCaseAnalysis/Company-UnresolvedVolume?:language=en-US&:sid=&:redirect=auth&:display_count=n&:origin=viz_share_link

**Key Findings**
Equifax, Experian, and TransUnion account for the largest raw unresolved complaint volumes. Capital One and JPMorgan Chase show the highest 90-day persistence rates among large banks. Student loans are the worst-performing product category by persistence rate. A long tail of complaints remains open beyond 450 days, with some exceeding 600 days.
