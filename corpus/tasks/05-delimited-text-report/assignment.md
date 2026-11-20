# Membership fee report from the club export

Our sports club exports its membership fees from an old accounting program as a text file, and the treasurer checks it by hand every quarter. Please write a Dart package named `fee_report` that reads such a file, checks it and prints a report.

The directory you are in is empty. Create the package here.

## The file

- Text in UTF-8, sometimes with a byte order mark, lines ending in `\n` or `\r\n`.
- Fields are separated by semicolons. A field can be put in double quotes; inside quotes a semicolon or a line break is part of the field, and a double quote is written twice.
- The first line names the columns. Their order differs between exports, and there can be columns we do not use. The ones we need are `member_no`, `name`, `joined`, `category`, `fee`, `paid_on`.
- Empty lines and lines starting with `#` are skipped.

A valid row has:

- `member_no`: the letter `M` and six digits, unique in the file.
- `name`: not empty.
- `joined`: a date written `dd.mm.yyyy`, not in the future.
- `category`: `adult`, `junior`, `senior` or `family`, in any letter case.
- `fee`: an amount with a decimal comma and at most two decimals, such as `120,00` or `85,5`; a dot may group thousands (`1.250,00`). Never negative.
- `paid_on`: empty when the fee is not paid yet, otherwise a date like `joined`, and not before `joined`.

## The report

- How many rows were read, how many are valid and how many are not.
- Per category: number of members, fees due, fees paid, fees open.
- The same in total.
- The members with open fees, oldest membership first.
- Every invalid row with its line number in the file, the column and what is wrong with it. A row with several mistakes lists all of them. Invalid rows count towards nothing else.

Amounts must add up exactly, to the cent.

## The program

`dart run fee_report <file>` prints the report as readable text; `--format json` prints it as JSON for the club's website. The exit code is 0 when every row is valid, 1 when the report lists invalid rows, and 2 when the file cannot be read at all (missing, not text, required column missing).

The reading and checking must also be usable as a library, without the command line, taking the text and today's date as arguments.

## Tests

Please add tests for the format details and for each validation, and one for a complete small file.

The package targets Dart 3.11 or later. It must compile, and `dart test` must pass.
