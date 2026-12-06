
module Semantic where
import AST
import SymbolTable

-- Verificação de Expressões

-- Função para verificar o tipo de uma expressão
checkExp :: SymbolTable -> Exp -> Type
checkExp _ (IntLit _)    = TypeInt
checkExp _ (RealLit _)   = TypeReal
checkExp _ (StringLit _) = TypeString
checkExp _ TrueLit       = TypeBool
checkExp _ FalseLit      = TypeBool
checkExp table (Var ident) = case lookupSymbol ident table of
    Just info -> symbolType info
    Nothing -> error ("Undefined variable: " ++ ident)


-- Expressões aritméticas
checkExp table (Add exp1 exp2)     = checkArithExp table "addition" exp1 exp2
checkExp table (Sub exp1 exp2)     = checkArithExp table "subtraction" exp1 exp2
checkExp table (Mult exp1 exp2)    = checkArithExp table "multiplication" exp1 exp2
checkExp table (RealDiv exp1 exp2) = 
    let t1 = checkExp table exp1
        t2 = checkExp table exp2
     in case (t1, t2) of
         (TypeInt, TypeInt)   -> TypeReal
         (TypeReal, TypeReal) -> TypeReal
         (TypeInt, TypeReal)  -> TypeReal
         (TypeReal, TypeInt)  -> TypeReal
         _ -> error ("Type error in  real division")
checkExp table (Div exp1 exp2) = checkDivModExp table "integer division" exp1 exp2
checkExp table (Mod exp1 exp2) = checkDivModExp table "mod" exp1 exp2


-- Expressões booleanas com operadores lógicos
checkExp table (Not exp) =
    let t = checkExp table exp
    in if t == TypeBool
        then TypeBool 
        else error "Type error in not expression"
checkExp table (And exp1 exp2) = checkExpBinOp table "and" exp1 exp2
checkExp table (Or exp1 exp2) = checkExpBinOp table "or" exp1 exp2


-- Expressões booleanas com operadores de comparação
checkExp table (Eq exp1 exp2)  = checkExpEqOp table "equal" exp1 exp2
checkExp table (Neq exp1 exp2) = checkExpEqOp table "not-equal" exp1 exp2
checkExp table (Lt exp1 exp2)  = checkExpRelOp table "less-than" exp1 exp2
checkExp table (Gt exp1 exp2)  = checkExpRelOp table "greater-than" exp1 exp2
checkExp table (Le exp1 exp2)  = checkExpRelOp table "less-than-or-equal" exp1 exp2
checkExp table (Ge exp1 exp2)  = checkExpRelOp table "greater-than-or-equal" exp1 exp2


--Funções auxiliares de verificação de Expressões--


-- Valida operações atirméticas (+,-,*) com promoção implícita de Integer para Real
checkArithExp :: SymbolTable -> String -> Exp -> Exp -> Type
checkArithExp table op exp1 exp2 = 
    let t1 = checkExp table exp1
        t2 = checkExp table exp2
    in case (t1, t2) of
        (TypeInt, TypeInt)   -> TypeInt
        (TypeReal, TypeReal) -> TypeReal
        (TypeInt, TypeReal)  -> TypeReal
        (TypeReal, TypeInt)  -> TypeReal
        _ -> error ("Type error in " ++ op)


-- Valida a divisão inteira (div) e resto (mod), aceitando apenas operandos inteiros
checkDivModExp :: SymbolTable -> String -> Exp -> Exp -> Type
checkDivModExp table op exp1 exp2 = 
    let t1 = checkExp table exp1
        t2 = checkExp table exp2
    in case (t1, t2) of
        (TypeInt, TypeInt) -> TypeInt
        _ -> error ("Type error in " ++ op)


-- Valida operadores lógicos binários (and,or)
checkExpBinOp :: SymbolTable -> String -> Exp -> Exp -> Type
checkExpBinOp table op exp1 exp2 =
    let t1 = checkExp table exp1
        t2 = checkExp table exp2
    in if t1 == TypeBool && t2 == TypeBool 
        then TypeBool 
        else error ("Type error in " ++ op ++ " expression")


--Valida operadores de igualdade (= e <>) para tipos numéricos e booleanos (exclui strings)
checkExpEqOp :: SymbolTable -> String -> Exp -> Exp -> Type
checkExpEqOp table op exp1 exp2 =
    let t1 = checkExp table exp1
        t2 = checkExp table exp2
    in case (t1, t2) of
        (TypeInt, TypeInt)   -> TypeBool
        (TypeReal, TypeReal) -> TypeBool
        (TypeInt, TypeReal)  -> TypeBool
        (TypeReal, TypeInt)  -> TypeBool
        (TypeBool, TypeBool) -> TypeBool
        _ -> error ("Type error in " ++ op ++ " expression")


--Valida operadores relacionais (<,>,<=,>=) para tipos numéricos
checkExpRelOp :: SymbolTable -> String -> Exp -> Exp -> Type
checkExpRelOp table op exp1 exp2 =
    let t1 = checkExp table exp1
        t2 = checkExp table exp2
    in case (t1, t2) of
        (TypeInt, TypeInt)   -> TypeBool
        (TypeReal, TypeReal) -> TypeBool
        (TypeInt, TypeReal)  -> TypeBool
        (TypeReal, TypeInt)  -> TypeBool
        _ -> error ("Type error in " ++ op ++ " expression")


-- Verificação de Instruções


--Valida semanticamente uma instrução do programa
checkStmt :: SymbolTable -> Stmt -> Bool
checkStmt table (AssignStmt ident exp)
    = case lookupSymbol ident table of
        Just info ->
            let varType = symbolType info
                expType = checkExp table exp
            in case (varType, expType) of
                (TypeReal, TypeInt) -> True
                _ | varType == expType -> True
                  | otherwise          -> error ("Type error in assignment to variable '" ++ ident ++ "'")
        Nothing -> error ("Undefined variable: " ++ ident)

checkStmt table (IfThenStmt cond stmt) = 
    checkStmtIfWhile table "if" cond stmt   

checkStmt table (IfThenElseStmt cond stmt1 stmt2) = 
    let condType = checkExp table cond
        check1 = checkStmt table stmt1
        check2 = checkStmt table stmt2
    in if condType == TypeBool
       then check1 && check2
       else error "Type error: condition in if-else statement is not boolean"

checkStmt table (WhileStmt cond stmt) = 
    checkStmtIfWhile table "while" cond stmt

checkStmt table (ReadStmt ident) = 
  case lookupSymbol ident table of
    Just info -> case symbolType info of
        TypeInt    -> True
        TypeReal   -> True
        TypeString -> True
        _ -> error ("Type error: variable '" ++ ident ++ "' is not of a readable type")
    Nothing -> error ("Undefined variable: " ++ ident)

checkStmt table (WriteStmt exp) = 
    let expType = checkExp table exp
    in case expType of
        TypeInt    -> True
        TypeReal   -> True
        TypeString -> True
        TypeBool   -> True

checkStmt table (CompoundStmt stmt1 stmt2) = 
    checkStmt table stmt1 && checkStmt table stmt2


-- Função auxiliar comum para validar a condição e o corpo de instruções if e while
checkStmtIfWhile :: SymbolTable -> String -> Exp -> Stmt -> Bool
checkStmtIfWhile table op cond stmt = 
    let condType = checkExp table cond
    in if condType == TypeBool
       then checkStmt table stmt
       else error ("Type error: condition in " ++ op ++ " statement is not boolean")


--Validação de Declarações e do Programa--


-- Converte a árvore de declarações numa lista de pares (identificador, SymbolInfo)
extractDeclrs :: Declrs -> [(String, SymbolInfo)]
-- para o caso exemplo: a,b : integer;
extractDeclrs (Declr vars t) = [(var, SymbolInfo t) | var <- vars]
--para o caso de múltiplas declarações separadas por ';'
extractDeclrs (CompoundDeclr d1 d2) = extractDeclrs d1 ++ extractDeclrs d2


-- Verifica e rejeita declarações duplicadas de variáveis
checkDuplicates :: [(String, SymbolInfo)] -> [(String, SymbolInfo)]
checkDuplicates [] = []
checkDuplicates ((ident, info):xs)  
    | any sameName xs = error ("Duplicate variable declaration: " ++ ident)
    | otherwise = (ident, info) : checkDuplicates xs
  where 
    sameName (nome, _) = nome == ident


-- Ponto de entrada da análise semântica: constrói a tabela de símbolos e valida o programa
checkProgram :: Program -> SymbolTable
checkProgram (Prog _ declars stmt) =
    let table = insertBlock (checkDuplicates (extractDeclrs declars)) emptyTable
    in if checkStmt table stmt
        then table
        else error "Semantic error in program"
checkProgram (ProgWithoutVar _ stmt) = 
    if checkStmt emptyTable stmt
        then emptyTable
        else error "Semantic error in program"
