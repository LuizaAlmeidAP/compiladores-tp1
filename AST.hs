module AST where

--programa principal
data Program = Prog String Declrs Stmt          --program Nome; var...begin...end.
            | ProgWithoutVar String Stmt        --program Nome; begin...end.
            deriving (Show, Eq)

--declaracoes de variáveis
data Declrs = Declr [String] Type                
            | CompoundDeclr Declrs Declrs       --múltiplas declarações separadas por ';'
            deriving (Show, Eq)

--tipos de dados
data Type = TypeInt
            |TypeReal
            |TypeBool
            |TypeString
            deriving (Show, Eq)

--comandos/instruções
data Stmt = AssignStmt String Exp               -- x := 10
            |IfThenStmt Exp Stmt    
            |IfThenElseStmt Exp Stmt Stmt
            |WhileStmt Exp Stmt
            |ReadStmt String
            |WriteStmt Exp
            |CompoundStmt Stmt Stmt             --comandos separados por ';'
            deriving (Show, Eq)

--expressões
data Exp = Var String
        | IntLit Int
        | RealLit Float
        | StringLit String
        --operadores aritméticos
        | Add Exp Exp
        | Sub Exp Exp
        | Mult Exp Exp
        | RealDiv Exp Exp
        | Div Exp Exp
        | Mod Exp Exp        
        | TrueLit
        | FalseLit
        --operadores lógicos
        | And Exp Exp
        | Or Exp Exp
        | Not Exp
        --operadores de comparação
        | Eq Exp Exp
        | Neq Exp Exp
        | Lt Exp Exp
        | Gt Exp Exp
        | Le Exp Exp
        | Ge Exp Exp
        deriving (Show, Eq)
