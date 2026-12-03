module Intermediate where

import Control.Monad.State
import AST
import SymbolTable (SymbolTable, SymbolInfo(..), lookupSymbol)
import Semantic (checkExp)

type Temp  = String 
type Label = String
type Var   = String 

--entradas que vao para a seccao .data no MIPS
data DataEntry
    = DataVar Var String String --variavel global:nome, tipo MIPS (.word/.float), valor inicial
    | DataString Label String --etiqueta e conteudo (str0: .asciiz "batata")
    | DataFloat Label Float --etiqueta e valor (flt0: .float 3.14)
    | DataBuffer Label Int --espaco reservado apra read(string). etiqueta e tamanho em bytes
    deriving (Show, Eq)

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

--intrucoes do codigo intermedio de 3 enderecos
data Instr
    = MOVE Type Temp Temp --temp1 := temp2
    | MOVEI Temp Int --temp1 := num (inteiro ou booleando 1/0)
    | LOAD Type Temp Var --temp1 := var
    | LOADF Temp Label --fTemp := fltLabel
    | LOADA Temp Label --temp:= &strLabel
    | STORE Type Temp Var --var:=temp
    | INT2REAL Temp Temp --fDest := int_to_real(tSrc)
    | OP Type BinOp Temp Temp Temp   
    | OPI BinOp Temp Temp Int
    | LABEL Label
    | JUMP Label
    | COND Type Temp BinOp Temp Label Label
    | CONDI Temp BinOp Int Label Label
    | WRITE Type Temp
    | READ Type Var
    | READSTR Var Label
    deriving (Show, Eq)


--contadores de temporarios, etiquetas e buufers
data Supply = Supply {
    tempCount :: Int,
    floatCount :: Int,
    labelCount :: Int,
    litCount :: Int,
    bufCount :: Int,
    dataList :: [DataEntry] -- .data - lista de dados estaticos acumulados
}

--gera um novo temp inteiro/bool/endereco ($t)
newTemp :: State Supply Temp
newTemp = do
    s <- get
    put s { tempCount = tempCount s+1 }
    return ("t" ++ show (tempCount s))

--gera um novo temp real ($f no mips)
newFloatTemp :: State Supply Temp
newFloatTemp = do
    s <- get
    put s { floatCount = floatCount s+1 }
    return ("f" ++ show (floatCount s))

--recicla temp assim que um subexpressao termina para evitar o esgotamento dos registos mips
popTemp :: Int -> State Supply ()
popTemp n = do
    s <- get
    put s { tempCount = tempCount s-n }

popFloatTemp :: Int -> State Supply ()
popFloatTemp n = do
    s <- get
    put s { floatCount = floatCount s-n }

--gera novos registos de acordo com o tipo em questao
newTempFor :: Type -> State Supply Temp
newTempFor TypeReal = newFloatTemp --f0,f1...
newTempFor _ = newTemp --t0,t1...

popTempFor :: Type -> Int -> State Supply ()
popTempFor TypeReal n = popFloatTemp n
popTempFor _  n = popTemp n

--gera uma etiqueta de salto L0,L1....
newLabel :: State Supply Label
newLabel = do
    s <- get
    put s { labelCount = labelCount s+1 }
    return ("L" ++ show (labelCount s))

--gera uma nova etiqueta para literais em .data str0,flt1....
newLitLabel :: String -> State Supply Label
newLitLabel prefix = do
    s <- get
    put s { litCount = litCount s+1 }
    return (prefix ++ show (litCount s))

--gera nova etiqueta de bufefer para leitura de strings buf0, buf1....
newBufLabel :: State Supply Label
newBufLabel = do
    s <- get
    put s { bufCount = bufCount s+1 }
    return ("buf" ++ show (bufCount s))

--adiciona uma entrada À seccao .data
addData :: DataEntry -> State Supply ()
addData entry = do
    s <- get
    put s { dataList = entry : dataList s }


--executa a traducao completa 
transProgram :: Program -> SymbolTable -> ([DataEntry], [Instr])
transProgram (Prog _ declrs stm) table = runTrans (Just declrs) stm  table
transProgram (ProgWithoutVar _ stm) table = runTrans Nothing stm table
--Just e Nothing servem para nao precisar repetir o codigo do runTrans

runTrans :: Maybe Declrs -> Stmt -> SymbolTable -> ([DataEntry], [Instr])
runTrans maybeDeclrs stm table =
    let initialSupply = Supply 0 0 0 0 0 [] --inicial todos os contadores a 0 e a lista dataList vazia
        action = do
            case maybeDeclrs of 
                Just declrs -> transDeclrs declrs --se houver declaracoes chama transDeclrs para registar as variaveis em dataList
                Nothing -> return ()
            transStm stm table --para traduzir o corpo do programa
        (code, finalSupply) = runState action initialSupply --executa a receita das linhas anteriores
        --e guarda a lista de instrucoes em code
    in (reverse (dataList finalSupply), code) --devolve os dados. o reverse pq addData acrescenta cada entrada
    --ao inicio da lista oq leva a deixa de tras para a frente
    --pensei em alterar como addData adiciona novos elementos para a lista para que as entradas fossem acrescentadas no fim
    --mas o custo seria de On^2 em vez de On no final


--traducao das declaracoes
transDeclrs :: Declrs -> State Supply ()
transDeclrs (CompoundDeclr d1 d2) = do
    transDeclrs d1
    transDeclrs d2
transDeclrs (Declr names t) = do
    let (mipsType, defVal) = typeToDataSpec t
    addVars names mipsType defVal

--regista cada variavel na seccao .data uma a uma
addVars :: [Var] -> String -> String -> State Supply ()
addVars [] _ _ = return ()
addVars (name:rest) mipsType defVal = do
    addData (DataVar name mipsType defVal)
    addVars rest mipsType defVal

--mapeamento dos tipos de pascal para .data do mips
--word tem a ver com o tamanho que vai ser usada na memoria e nao se é string
--float poderia ser word mas precisamos sinalizar que o numero naodeve ser tratado com um numero "normal"
typeToDataSpec :: Type -> (String, String)
typeToDataSpec TypeInt = (".word", "0")
typeToDataSpec TypeBool = (".word", "0")
typeToDataSpec TypeReal = (".float", "0.0")
typeToDataSpec TypeString = (".word", "0")




--traducao de comandos
transStm :: Stmt -> SymbolTable -> State Supply [Instr]

--atribuiçoes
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


--sequencia de comandos begin...end
transStm (CompoundStmt stm1 stm2) table = do
    code1 <- transStm stm1 table
    code2 <- transStm stm2 table
    return (code1 ++ code2)

--condicional if cond then stm1
transStm (IfThenStmt cond stm1) table = do
    label1 <- newLabel
    label2 <- newLabel
    code1 <- transCond cond table label1 label2
    code2 <- transStm stm1 table
    return (code1 ++ [LABEL label1] ++ code2 ++ [LABEL label2])

--condiconal if cond then stm1 else stm2
transStm (IfThenElseStmt cond stm1 stm2) table = do
    label1 <- newLabel
    label2 <- newLabel
    label3 <- newLabel
    code1 <- transCond cond table label1 label2
    code2 <- transStm stm1 table
    code3 <- transStm stm2 table
    return (code1 ++ [LABEL label1] ++ code2 ++ [JUMP label3] ++ [LABEL label2] ++ code3 ++ [LABEL label3])


--while cond do stm1
transStm (WhileStmt cond stm1) table = do
    label1 <- newLabel
    label2 <- newLabel
    label3 <- newLabel
    code1 <- transCond cond table label2 label3
    code2 <- transStm stm1 table
    return ([LABEL label1] ++ code1 ++ [LABEL label2] ++ code2 ++ [JUMP label1, LABEL label3])


transStm (ReadStmt var) table = do
    let varType = getVarType var table
    case varType of
        TypeString -> do
            bufLabel <- newBufLabel
            addData (DataBuffer bufLabel 256)
            return [READSTR var bufLabel]
        _ -> return [READ varType var]

transStm (WriteStmt expr) table = do
    let expType = checkExp table expr
    dest <- newTempFor expType
    code <- transExpr expr table dest
    popTempFor expType 1
    return (code ++ [WRITE expType dest])




--traducao de expressoes
transExpr :: Exp -> SymbolTable -> Temp -> State Supply [Instr]

--literais e variaveis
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


--OPI apenas apra constantes inteiras
--add,sub,mult. r+1 mas r é real -> nao da para gerar OPI oq faz com que esta funcao falhe e desça para a regra geral add que trata da conversao de 1 para real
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
--a semantica ja garante que div e mod so aceitam operandos inteiros
transExpr (Div e1 (IntLit n)) table dest = transBinOpI OpDiv e1 n table dest
transExpr (Mod e1 (IntLit n)) table dest = transBinOpI OpMod e1 n table dest


--quando nenhuma OPI se aplica, a execucao cai nestas regras gerais
--op aritmetica binarias
--o @ permite abrir o construtor para aceder a e1 e e2 
--usa checkExp para determinar que o tipo do resultado
transExpr expr@(Add e1 e2) table dest = transArithOp OpPlus (checkExp table expr) e1 e2 table dest
transExpr expr@(Sub e1 e2) table dest = transArithOp OpMinus (checkExp table expr) e1 e2 table dest
transExpr expr@(Mult e1 e2) table dest = transArithOp OpMult (checkExp table expr) e1 e2 table dest
transExpr (RealDiv e1 e2) table dest = transArithOp OpRealDiv TypeReal e1 e2 table dest
transExpr (Div e1 e2) table dest = transArithOp OpDiv TypeInt e1 e2 table dest
transExpr (Mod e1 e2) table dest = transArithOp OpMod TypeInt e1 e2 table dest


--condicoes usadas como expressoes como ativo := (x>5) and valido ou write(a=b)
--avalia com transCond e atribui 1 ou 0 a dest
transExpr cond table dest = do
    label1 <- newLabel
    label2 <- newLabel
    label3 <- newLabel
    code1 <- transCond cond table label1 label2
    return (code1 ++ [LABEL label1, MOVEI dest 1, JUMP label3] ++ [LABEL label2, MOVEI dest 0, LABEL label3])

--avalia uma exp garantindo resultado real e insere INT2REAL se a exp for int
transExprAsReal :: Exp -> SymbolTable -> Temp -> State Supply [Instr]
transExprAsReal expr table fDest =
    if checkExp table expr == TypeReal then
        transExpr expr table fDest
    else do
        tInt <- newTemp
        code <- transExpr expr table tInt
        popTemp 1
        return (code ++ [INT2REAL fDest tInt])

--traducao de um op arit com constante imediata OPI
transBinOpI :: BinOp -> Exp -> Int -> SymbolTable -> Temp -> State Supply [Instr]
transBinOpI op expr n table dest = do
    t <- newTemp
    code1 <- transExpr expr table t
    popTemp 1
    return (code1 ++ [OPI op dest t n])

--traducao de op aritmetica binaria
transArithOp :: BinOp -> Type -> Exp -> Exp -> SymbolTable -> Temp -> State Supply [Instr]
transArithOp op TypeReal e1 e2 table dest = do
    f1 <- newFloatTemp
    f2 <- newFloatTemp
    --converte caso necessario o inteiro para real dai usar transExprAsReal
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



--traducao de condicoes
transCond :: Exp -> SymbolTable -> Label -> Label -> State Supply [Instr]

transCond TrueLit _ labelt _ = return [JUMP labelt]
transCond FalseLit _ _ labelf = return [JUMP labelf]

transCond (Not cond1) table labelt labelf = transCond cond1 table labelf labelt

--avalia conde2 se cond1 for verdadeira
transCond (And cond1 cond2) table labelt labelf = do
    label2 <- newLabel
    code1 <- transCond cond1 table label2 labelf
    code2 <- transCond cond2 table labelt labelf
    return (code1 ++ [LABEL label2] ++ code2)

--avalia cond2 se cond1 for falsa
transCond (Or cond1 cond2) table labelt labelf = do
    label2 <- newLabel
    code1 <- transCond cond1 table labelt label2
    code2 <- transCond cond2 table labelt labelf
    return (code1 ++ [LABEL label2] ++ code2)

--comparacoes 
transCond (Eq e1 e2) table labelt labelf = transRelOp OpEq e1 e2 table labelt labelf
transCond (Neq e1 e2) table labelt labelf = transRelOp OpNeq e1 e2 table labelt labelf
transCond (Lt e1 e2) table labelt labelf = transRelOp OpLt e1 e2 table labelt labelf
transCond (Le e1 e2) table labelt labelf = transRelOp OpLteq e1 e2 table labelt labelf
transCond (Gt e1 e2) table labelt labelf = transRelOp OpGt e1 e2 table labelt labelf
transCond (Ge e1 e2) table labelt labelf = transRelOp OpGteq e1 e2 table labelt labelf

--ex: variavel booleana isolado if ativo then
--traduz a exp para um temp e compara com 0
transCond expr table labelt labelf = do
    t <- newTemp
    code1 <- transExpr expr table t
    popTemp 1
    return (code1 ++ [CONDI t OpNeq 0 labelt labelf])



--traducao das comparacoes
--promove ambos para real se um deles for real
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


--obtem o tipo de var na table
getVarType :: Var -> SymbolTable -> Type
getVarType v table = case lookupSymbol v table of
    Just info -> symbolType info
    Nothing -> error ("Intermediate error: undefined variable " ++ v)



--impressao do codigo de 3 enderecos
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
