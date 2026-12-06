module Intermediate where

import Control.Monad.State
import AST
import SymbolTable (SymbolTable, SymbolInfo(..), lookupSymbol)
import Semantic (checkExp)

--Tipos de Código Intermédio (TAC) --

type Temp  = String 
type Label = String
type Var   = String 

--Entradas estáticas destinadas à secção .data do código MIPS
data DataEntry
    = DataVar Var String String --Variável global: nome, diretiva MIPS (.word/.float), valor inicial
    | DataString Label String   --Literal de texto: etiqueta e conteúdo (ex: str0: .asciiz "moon")
    | DataFloat Label Float     --Literal real: etiqueta e valor (ex: flt0: .float 3.14)
    | DataBuffer Label Int      --Buffer para leitura de strings: etiqueta e tamanho em bytes
    deriving (Show, Eq)

--Operadores binários suportaados no código intermédio
data BinOp
    = OpPlus
    | OpMinus
    | OpMult
    | OpRealDiv
    | OpDiv
    | OpMod
    | OpEq
    | OpNeq
    | OpLt
    | OpLteq
    | OpGt
    | OpGteq
    deriving (Show, Eq)

--Intrucoes do código intermédio de 3 enderecos
data Instr
    = MOVE Type Temp Temp                   --temp1 := temp2
    | MOVEI Temp Int                        --temp1 := constante (inteiro ou booleando 1/0)
    | LOAD Type Temp Var                    --temp1 := var
    | LOADF Temp Label                      --fTemp := fltLabel
    | LOADA Temp Label                      --temp  := &strLabel
    | STORE Type Temp Var                   --var   := temp
    | INT2REAL Temp Temp                    --fDest := int_to_real(tSrc)
    | OP Type BinOp Temp Temp Temp          --dest  := t1 op t2
    | OPI BinOp Temp Temp Int               --dest  := t1 op constante
    | LABEL Label                           --Etiqueta de salto
    | JUMP Label                            --Salto incondicional
    | COND Type Temp BinOp Temp Label Label --Salto condicional entre temporários
    | CONDI Temp BinOp Int Label Label      --Salto condicional com constante imediata
    | WRITE Type Temp                       --Escrita de expressão
    | READ Type Var                         --Leitura para variável (Integer ou Real)
    | READSTR Var Label                     --Leitura de string com buffer associado
    deriving (Show, Eq)


--Gestão de estado (contadores e secção de dados)

--Mant´m os contadores de temporários, etiquetas, literais, buffers e dados estáticos
data Supply = Supply {
    tempCount :: Int,
    floatCount :: Int,
    labelCount :: Int,
    litCount :: Int,
    bufCount :: Int,
    dataList :: [DataEntry] --Entradas estáticas acumuladas para a secção .data
}

--Gera um novo temporário inteiro/booleano/endereço (t0, t1 ...)
newTemp :: State Supply Temp
newTemp = do
    s <- get
    put s { tempCount = tempCount s+1 }
    return ("t" ++ show (tempCount s))

--Gera um novo temporário real (f0, f1...)
newFloatTemp :: State Supply Temp
newFloatTemp = do
    s <- get
    put s { floatCount = floatCount s+1 }
    return ("f" ++ show (floatCount s))

--Recicla temporários inteiros após o fim de uma subexpressão para evitar esgotar os registos
popTemp :: Int -> State Supply ()
popTemp n = do
    s <- get
    put s { tempCount = tempCount s-n }

--Recicla temporários reais após o fim de uma subexpressão
popFloatTemp :: Int -> State Supply ()
popFloatTemp n = do
    s <- get
    put s { floatCount = floatCount s-n }

--Seleciona automaticamente o gerador temporário consoante o tipo
newTempFor :: Type -> State Supply Temp
newTempFor TypeReal = newFloatTemp --f0,f1...
newTempFor _ = newTemp --t0,t1...

--Liberta temporários consoante o tipo
popTempFor :: Type -> Int -> State Supply ()
popTempFor TypeReal n = popFloatTemp n
popTempFor _  n = popTemp n

--Gera uma nova etiqueta de salto (L0,L1...)
newLabel :: State Supply Label
newLabel = do
    s <- get
    put s { labelCount = labelCount s+1 }
    return ("L" ++ show (labelCount s))

--Gera uma nova etiqueta para literais em .data (ex: str0,flt1...)
newLitLabel :: String -> State Supply Label
newLitLabel prefix = do
    s <- get
    put s { litCount = litCount s+1 }
    return (prefix ++ show (litCount s))

--Gera uma nova etiqueta de bufefer para leitura de strings (buf0, buf1...)
newBufLabel :: State Supply Label
newBufLabel = do
    s <- get
    put s { bufCount = bufCount s+1 }
    return ("buf" ++ show (bufCount s))

--Regista uma nova entrada na lista de dados estáticos (.data)
addData :: DataEntry -> State Supply ()
addData entry = do
    s <- get
    put s { dataList = entry : dataList s }



--Tradução do Programa e das Declarações--


--Ponto de entrada da geração de código intermédio
transProgram :: Program -> SymbolTable -> ([DataEntry], [Instr])
transProgram (Prog _ declrs stm) table = runTrans (Just declrs) stm  table
transProgram (ProgWithoutVar _ stm) table = runTrans Nothing stm table

--Executa o estado de tradução e devolve os dados estáticos por ordem de declaração e o TAC
runTrans :: Maybe Declrs -> Stmt -> SymbolTable -> ([DataEntry], [Instr])
runTrans maybeDeclrs stm table =
    let initialSupply = Supply 0 0 0 0 0 [] --inicial todos os contadores a 0 e a lista dataList vazia
        action = do
            case maybeDeclrs of 
                Just declrs -> transDeclrs declrs --se houver declarações chama transDeclrs para registar as variáveis em dataList
                Nothing -> return ()
            transStm stm table
        (code, finalSupply) = runState action initialSupply 
    in (reverse (dataList finalSupply), code)
    --Inverte dataList no final em O(n), já que addData insere sempre à cabeça


--Percorre a árvore de declarações e regista cada variável na secção .data
transDeclrs :: Declrs -> State Supply ()
transDeclrs (CompoundDeclr d1 d2) = do
    transDeclrs d1
    transDeclrs d2
transDeclrs (Declr names t) = do
    let (mipsType, defVal) = typeToDataSpec t
    addVars names mipsType defVal

--Regista cada variável na lista de dados estáticos
addVars :: [Var] -> String -> String -> State Supply ()
addVars [] _ _ = return ()
addVars (name:rest) mipsType defVal = do
    addData (DataVar name mipsType defVal)
    addVars rest mipsType defVal

--Mapeia cada tipo de Pascal para a diretiva e valor inicial correspondentes no MIPS
typeToDataSpec :: Type -> (String, String)
typeToDataSpec TypeInt = (".word", "0")
typeToDataSpec TypeBool = (".word", "0")
typeToDataSpec TypeReal = (".float", "0.0")
typeToDataSpec TypeString = (".word", "0")


--Tradução de Instruções--


transStm :: Stmt -> SymbolTable -> State Supply [Instr]

--Atribuição (com promoção para Real quando a variável destino é Real)
transStm (AssignStmt var expr) table = do
    let varType = getVarType var table
    if varType == TypeReal then do
        dest <- newFloatTemp
        code <- transExprAsReal expr table dest
        popFloatTemp 1
        return (code ++ [STORE TypeReal dest var])
    else do
        dest <- newTemp
        code <- transExpr expr table dest
        popTemp 1
        return (code ++ [STORE varType dest var])


--Sequência de instruções (begin...end)
transStm (CompoundStmt stm1 stm2) table = do
    code1 <- transStm stm1 table
    code2 <- transStm stm2 table
    return (code1 ++ code2)

--Condicional if cond then stm1
transStm (IfThenStmt cond stm1) table = do
    label1 <- newLabel
    label2 <- newLabel
    code1 <- transCond cond table label1 label2
    code2 <- transStm stm1 table
    return (code1 ++ [LABEL label1] ++ code2 ++ [LABEL label2])

--Condiconal if cond then stm1 else stm2
transStm (IfThenElseStmt cond stm1 stm2) table = do
    label1 <- newLabel
    label2 <- newLabel
    label3 <- newLabel
    code1 <- transCond cond table label1 label2
    code2 <- transStm stm1 table
    code3 <- transStm stm2 table
    return (code1 ++ [LABEL label1] ++ code2 ++ [JUMP label3] ++ [LABEL label2] ++ code3 ++ [LABEL label3])

--Ciclo while cond do stm1
transStm (WhileStmt cond stm1) table = do
    label1 <- newLabel
    label2 <- newLabel
    label3 <- newLabel
    code1 <- transCond cond table label2 label3
    code2 <- transStm stm1 table
    return ([LABEL label1] ++ code1 ++ [LABEL label2] ++ code2 ++ [JUMP label1, LABEL label3])

--Leitura de variável (reserva um buffer de 256 bytes no caso de String)
transStm (ReadStmt var) table = do
    let varType = getVarType var table
    case varType of
        TypeString -> do
            bufLabel <- newBufLabel
            addData (DataBuffer bufLabel 256)
            return [READSTR var bufLabel]
        _ -> return [READ varType var]

--Escrita do resultado de uma expressão
transStm (WriteStmt expr) table = do
    let expType = checkExp table expr
    dest <- newTempFor expType
    code <- transExpr expr table dest
    popTempFor expType 1
    return (code ++ [WRITE expType dest])


--Tradução de Expressões--


transExpr :: Exp -> SymbolTable -> Temp -> State Supply [Instr]

--Literais e variáveis
transExpr (IntLit n) _ dest = return [MOVEI dest n]
transExpr TrueLit _ dest = return [MOVEI dest 1]
transExpr FalseLit _ dest = return [MOVEI dest 0]
transExpr (RealLit r) _ dest = do
    lbl <- newLitLabel "flt"
    addData (DataFloat lbl r)
    return [LOADF dest lbl]
transExpr (StringLit str) _ dest = do
    lbl <- newLitLabel "str"
    addData (DataString lbl str)
    return [LOADA dest lbl]
transExpr (Var v) table dest = return [LOAD (getVarType v table) dest v]


--Otimização com instruções imediatas (OPI) para operações inteiras com literais
-- Quando o outro operando é Real, a guarda falha e a tradução segue para as regras gerais abaixo
transExpr (Add e1 (IntLit n)) table dest
    | checkExp table e1 == TypeInt = transBinOpI OpPlus e1 n table dest 
transExpr (Add (IntLit n) e2) table dest
    | checkExp table e2 == TypeInt = transBinOpI OpPlus e2 n table dest
transExpr (Sub e1 (IntLit n)) table dest
    | checkExp table e1 == TypeInt = transBinOpI OpMinus e1 n table dest
transExpr (Mult e1 (IntLit n)) table dest
    | checkExp table e1 == TypeInt = transBinOpI OpMult e1 n table dest
transExpr (Mult (IntLit n) e2) table dest
    | checkExp table e2 == TypeInt = transBinOpI OpMult e2 n table dest
transExpr (Div e1 (IntLit n)) table dest = transBinOpI OpDiv e1 n table dest
transExpr (Mod e1 (IntLit n)) table dest = transBinOpI OpMod e1 n table dest


--Operações aritméticas binárias gerais (interios e reais)
transExpr expr@(Add e1 e2) table dest = transArithOp OpPlus (checkExp table expr) e1 e2 table dest
transExpr expr@(Sub e1 e2) table dest = transArithOp OpMinus (checkExp table expr) e1 e2 table dest
transExpr expr@(Mult e1 e2) table dest = transArithOp OpMult (checkExp table expr) e1 e2 table dest
transExpr (RealDiv e1 e2) table dest = transArithOp OpRealDiv TypeReal e1 e2 table dest
transExpr (Div e1 e2) table dest = transArithOp OpDiv TypeInt e1 e2 table dest
transExpr (Mod e1 e2) table dest = transArithOp OpMod TypeInt e1 e2 table dest


--Expressões condicionais usadas como valor (ex: atribuições booleanas ou write(a=b))
--Avalia a condição por saltos e materializa o resultado em 1 ou 0
transExpr cond table dest = do
    label1 <- newLabel
    label2 <- newLabel
    label3 <- newLabel
    code1 <- transCond cond table label1 label2
    return (code1 ++ [LABEL label1, MOVEI dest 1, JUMP label3] ++ [LABEL label2, MOVEI dest 0, LABEL label3])

--Avalia uma expressão garantindo resultado Real, inserindo INT2REAL se for Integer
transExprAsReal :: Exp -> SymbolTable -> Temp -> State Supply [Instr]
transExprAsReal expr table fDest =
    if checkExp table expr == TypeReal then
        transExpr expr table fDest
    else do
        tInt <- newTemp
        code <- transExpr expr table tInt
        popTemp 1
        return (code ++ [INT2REAL fDest tInt])

--Traduz uma operação binária inteira com constante imeadiata (OPI)
transBinOpI :: BinOp -> Exp -> Int -> SymbolTable -> Temp -> State Supply [Instr]
transBinOpI op expr n table dest = do
    t <- newTemp
    code1 <- transExpr expr table t
    popTemp 1
    return (code1 ++ [OPI op dest t n])

--Traduz uma operação aritmética binária, promovendo operandos para Real quando necessário
transArithOp :: BinOp -> Type -> Exp -> Exp -> SymbolTable -> Temp -> State Supply [Instr]
transArithOp op TypeReal e1 e2 table dest = do
    f1 <- newFloatTemp
    f2 <- newFloatTemp
    --converte caso necessário o inteiro para real
    code1 <- transExprAsReal e1 table f1
    code2 <- transExprAsReal e2 table f2
    popFloatTemp 2
    return (code1 ++ code2 ++ [OP TypeReal op dest f1 f2])
transArithOp op TypeInt e1 e2 table dest = do
    t1 <- newTemp
    t2 <- newTemp
    code1 <- transExpr e1 table t1
    code2 <- transExpr e2 table t2
    popTemp 2
    return (code1 ++ code2 ++ [OP TypeInt op dest t1 t2])
transArithOp _ t _ _ _ _ =
    error ("Intermediate error: invalid arithmetic type " ++ show t)


--Tradução de condições


transCond :: Exp -> SymbolTable -> Label -> Label -> State Supply [Instr]

--Constantes booleanas e negação (inverte as etiquetas de destino)
transCond TrueLit _ labelt _ = return [JUMP labelt]
transCond FalseLit _ _ labelf = return [JUMP labelf]
transCond (Not cond1) table labelt labelf = transCond cond1 table labelf labelt

--And: só avalia cond2 se cond1 for verdadeira
transCond (And cond1 cond2) table labelt labelf = do
    label2 <- newLabel
    code1 <- transCond cond1 table label2 labelf
    code2 <- transCond cond2 table labelt labelf
    return (code1 ++ [LABEL label2] ++ code2)

--Or: só avalia cond2 se cond1 for falsa
transCond (Or cond1 cond2) table labelt labelf = do
    label2 <- newLabel
    code1 <- transCond cond1 table labelt label2
    code2 <- transCond cond2 table labelt labelf
    return (code1 ++ [LABEL label2] ++ code2)

--Operadores relacionais
transCond (Eq e1 e2) table labelt labelf = transRelOp OpEq e1 e2 table labelt labelf
transCond (Neq e1 e2) table labelt labelf = transRelOp OpNeq e1 e2 table labelt labelf
transCond (Lt e1 e2) table labelt labelf = transRelOp OpLt e1 e2 table labelt labelf
transCond (Le e1 e2) table labelt labelf = transRelOp OpLteq e1 e2 table labelt labelf
transCond (Gt e1 e2) table labelt labelf = transRelOp OpGt e1 e2 table labelt labelf
transCond (Ge e1 e2) table labelt labelf = transRelOp OpGteq e1 e2 table labelt labelf

--Expressão booleana isolado (ex:if ativo then): compara o valor com 0
transCond expr table labelt labelf = do
    t <- newTemp
    code1 <- transExpr expr table t
    popTemp 1
    return (code1 ++ [CONDI t OpNeq 0 labelt labelf])

--Traduz comparações relacionais, promovendo ambos os operandos para Real se um deles for Real
transRelOp :: BinOp -> Exp -> Exp -> SymbolTable -> Label -> Label -> State Supply [Instr]
transRelOp op e1 e2 table labelt labelf =
    let t1 = checkExp table e1
        t2 = checkExp table e2
    in if t1==TypeReal || t2 == TypeReal then do
        f1 <- newFloatTemp
        f2 <- newFloatTemp
        code1 <- transExprAsReal e1 table f1
        code2 <- transExprAsReal e2 table f2
        popFloatTemp 2
        return (code1 ++ code2 ++ [COND TypeReal f1 op f2 labelt labelf])
    else do
        r1 <- newTemp
        r2 <- newTemp
        code1 <- transExpr e1 table r1
        code2 <- transExpr e2 table r2
        popTemp 2
        return (code1 ++ code2 ++ [COND TypeInt r1 op r2 labelt labelf])


--Obtém o tipo de uma variável na tabela de símbolos
getVarType :: Var -> SymbolTable -> Type
getVarType v table = case lookupSymbol v table of
    Just info -> symbolType info
    Nothing -> error ("Intermediate error: undefined variable " ++ v)


--Impressão do código de 3 endereços (TAC)--


--Formata a secção de dados e a lista de instruções TAC para visualização no terminal
printIntermediateCode :: ([DataEntry], [Instr]) -> String
printIntermediateCode (entries, instrs) = 
    let dataSection = if null entries
            then " (sem dados estaticos)\n"
            else unlines (map formatDataEntry entries)
        codeSection = unlines (map formatInstr instrs)
    in "---SECCAO DE DADOS (.data) ---\n" ++ dataSection ++ "\n---CODIGO DE 3 ENDERECOS (TAC) ---\n" ++ codeSection


formatDataEntry :: DataEntry -> String
formatDataEntry (DataVar name mipsType val) = " " ++ name ++ ": " ++ mipsType ++ " " ++ val
formatDataEntry (DataString lbl str) = " " ++ lbl ++ ": .asciiz " ++ show str
formatDataEntry (DataFloat lbl val) = " " ++ lbl ++ ": .float " ++ show val
formatDataEntry (DataBuffer lbl size) = " " ++ lbl ++ ": .space " ++ show size

formatInstr :: Instr -> String
formatInstr (MOVE _ t1 t2)  = "  " ++ t1 ++ " := " ++ t2
formatInstr (MOVEI t n) = "  " ++ t ++ " := " ++ show n
formatInstr (LOAD _ t v)   = "  " ++ t ++ " := " ++ v
formatInstr (LOADF t lbl)  = "  " ++ t ++ " := " ++ lbl
formatInstr (LOADA t lbl)  = "  " ++ t ++ " := &" ++ lbl
formatInstr (STORE _ t v) = "  " ++ v ++ " := " ++ t
formatInstr (INT2REAL fDest tSrc) = "  " ++ fDest ++ " := int_to_real(" ++ tSrc ++ ")"
formatInstr (OP _ op d t1 t2) = "  " ++ d ++ " := " ++ t1 ++ " " ++ formatBinOp op ++ " " ++ t2
formatInstr (OPI op d t n) = "  " ++ d ++ " := " ++ t ++ " " ++ formatBinOp op ++ " " ++ show n
formatInstr (LABEL lbl) = "LABEL " ++ lbl
formatInstr (JUMP lbl)  = "  JUMP " ++ lbl
formatInstr (COND _ t1 op t2 lT lF) = "  COND " ++ t1 ++ " " ++ formatBinOp op ++ " " ++ t2 ++ " " ++ lT ++ " " ++ lF
formatInstr (CONDI t op n lT lF) = "  COND " ++ t ++ " " ++ formatBinOp op ++ " " ++ show n ++ " " ++ lT ++ " " ++ lF
formatInstr (WRITE _ t) = "  WRITE " ++ t
formatInstr (READ _ v)  = "  READ " ++ v
formatInstr (READSTR v buf)  = "  READ " ++ v ++ " [" ++ buf ++ "]"

formatBinOp :: BinOp -> String
formatBinOp OpPlus = "+"
formatBinOp OpMinus = "-"
formatBinOp OpMult = "*"
formatBinOp OpRealDiv = "/"
formatBinOp OpDiv  = "div"
formatBinOp OpMod  = "mod"
formatBinOp OpEq = "="
formatBinOp OpNeq  = "<>"
formatBinOp OpLt = "<"
formatBinOp OpLteq= "<="
formatBinOp OpGt = ">"
formatBinOp OpGteq  = ">="
