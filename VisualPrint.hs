module VisualPrint where

import AST
import qualified Data.Map as Map
import Data.List (intercalate)
import SymbolTable (SymbolTable, SymbolInfo(..))

--símbolos visuais para desenhar a árvore
branch :: String
branch = "├── "

pipe :: String
pipe  =  "│   "

--função principal
visualPrintAST :: Program -> String
visualPrintAST prog = unlines (ppProgram prog)

--espaçamento e traços aos nós descendentes
indent :: [String] -> [String]
indent [] = []
indent (x:xs) = (branch ++ x) : map (pipe ++) xs

--desenha o nome do nó atual e processa os subníveis
draw :: String -> [[String]] -> [String]
draw name children = name : concatMap indent children

--programa principal
ppProgram :: Program -> [String]
ppProgram (Prog name declrs stmt) = draw "Program" [[name], ppDeclrs declrs, ppStmt stmt]
ppProgram (ProgWithoutVar name stmt) = draw "Program" [[name], ppStmt stmt]

--declarações
ppDeclrs :: Declrs -> [String]
ppDeclrs (Declr vars t) = draw "Declr" [[show vars], ppType t]
ppDeclrs (CompoundDeclr d1 d2) = draw "CompoundDeclr" [ppDeclrs d1, ppDeclrs d2]

---tipos de dados
ppType :: Type -> [String]
ppType TypeInt = ["Integer"]
ppType TypeReal = ["Real"]
ppType TypeBool = ["Boolean"]
ppType TypeString = ["String"]

--comandos
ppStmt :: Stmt -> [String]
ppStmt (AssignStmt var e) = draw "Assign" [[var], ppExp e]
ppStmt (IfThenStmt cond th) = draw "IfThen" [ppExp cond, ppStmt th]
ppStmt (IfThenElseStmt cond th el) = draw "IfThenElse" [ppExp cond, ppStmt th, ppStmt el]
ppStmt (WhileStmt cond body) = draw "While" [ppExp cond, ppStmt body]
ppStmt (ReadStmt var) = draw "Read" [[var]]
ppStmt (WriteStmt e) = draw "Write" [ppExp e]
ppStmt (CompoundStmt s1 s2) = draw "CompoundStmt" [ppStmt s1, ppStmt s2]

--expressões
ppExp :: Exp -> [String]
ppExp (Var s) = [s]
ppExp (IntLit i) = [show i]
ppExp (RealLit f) = [show f]
ppExp (StringLit s) = [show s]
ppExp (Add e1 e2) = draw "Add" [ppExp e1, ppExp e2]
ppExp (Sub e1 e2) = draw "Sub" [ppExp e1, ppExp e2]
ppExp (Mult e1 e2) = draw "Mult" [ppExp e1, ppExp e2]
ppExp (RealDiv e1 e2) = draw "RealDiv" [ppExp e1, ppExp e2]
ppExp (Div e1 e2) = draw "Div" [ppExp e1, ppExp e2]
ppExp (Mod e1 e2) = draw "Mod" [ppExp e1, ppExp e2]
--expressões booleanas
ppExp TrueLit = ["True"]
ppExp FalseLit = ["False"]
ppExp (Not e) = draw "Not" [ppExp e]
ppExp (And e1 e2) = draw "And" [ppExp e1, ppExp e2]
ppExp (Or e1 e2) = draw "Or" [ppExp e1, ppExp e2]
ppExp (Eq e1 e2) = draw "Eq" [ppExp e1, ppExp e2]
ppExp (Neq e1 e2) = draw "Neq" [ppExp e1, ppExp e2]
ppExp (Lt e1 e2) = draw "Lt" [ppExp e1, ppExp e2]
ppExp (Gt e1 e2) = draw "Gt" [ppExp e1, ppExp e2]
ppExp (Le e1 e2) = draw "Le" [ppExp e1, ppExp e2]
ppExp (Ge e1 e2) = draw "Ge" [ppExp e1, ppExp e2]           


visualPrintTable :: SymbolTable -> String
visualPrintTable table
    | Map.null table = "(Tabela de simbolos vazia - nenhuma variavel declarada)"
    | otherwise      = intercalate "\n" ([borda, header, borda] ++ linhas ++ [borda])
  where
    elementos    = Map.toList table --Mapa para lista
    --para não dividir, então fica com no minimo o tamanho da palavra "Variavel"
    maxNameLen = maximum (8 : map (length . fst) elementos) 
    maxTypeLen = 8 --Tamanho  maximo da coluna de tipos

    borda = "+" ++ replicate (maxNameLen + 2) '-' ++ "+" ++ replicate (maxTypeLen + 2) '-' ++ "+"
    header = "| " ++ padRight maxNameLen "Variavel" ++ " | " ++ padRight maxTypeLen "Tipo" ++ " |"

    linhas = [ "| " ++ padRight maxNameLen name ++ " | " ++ padRight maxTypeLen (formatType (symbolType info)) ++ " |"
           | (name, info) <- elementos
           ]

    padRight n str = str ++ replicate (n - length str) ' '

    formatType TypeInt    = "Integer"
    formatType TypeReal   = "Real"
    formatType TypeString = "String"
    formatType TypeBool   = "Boolean"

    