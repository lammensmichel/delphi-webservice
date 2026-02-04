program WebServer;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads, BaseUnix, Unix,
  {$ENDIF}
  SysUtils, Classes, Sockets, Process;

var
  DB_HOST, DB_PORT, DB_USER, DB_PASSWORD, DB_NAME: string;

// Execute une commande psql et retourne le résultat
function ExecSQL(const SQL: string): string;
var
  P: TProcess;
  Buffer: array[0..2047] of Byte;
  BytesRead: LongInt;
  OutputStr: string;
  ConnStr: string;
begin
  Result := '';
  OutputStr := '';
  ConnStr := Format('host=%s port=%s dbname=%s user=%s password=%s',
    [DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD]);

  P := TProcess.Create(nil);
  try
    P.Executable := 'psql';
    P.Parameters.Add(ConnStr);
    P.Parameters.Add('-t');  // Tuples only
    P.Parameters.Add('-A');  // Unaligned
    P.Parameters.Add('-c');
    P.Parameters.Add(SQL);
    P.Options := [poUsePipes, poStderrToOutPut];
    P.Execute;

    // Lire la sortie pendant que le process tourne (évite le deadlock)
    while P.Running or (P.Output.NumBytesAvailable > 0) do
    begin
      BytesRead := P.Output.Read(Buffer, SizeOf(Buffer));
      if BytesRead > 0 then
        OutputStr := OutputStr + Copy(PChar(@Buffer[0]), 1, BytesRead)
      else if P.Running then
        Sleep(10);
    end;

    Result := Trim(OutputStr);
  except
    on E: Exception do
      WriteLn('SQL Error: ', E.Message);
  end;
  P.Free;
end;

// Insère un utilisateur dans la base
function InsertUser(const Prenom, Nom, Email, Telephone, Pays: string; Newsletter: Boolean): Integer;
var
  SQL, NewsletterStr, Output: string;
  LineEnd: Integer;
begin
  if Newsletter then NewsletterStr := 'true' else NewsletterStr := 'false';
  SQL := Format(
    'INSERT INTO users (prenom, nom, email, telephone, pays, newsletter) ' +
    'VALUES (''%s'', ''%s'', ''%s'', ''%s'', ''%s'', %s) RETURNING id',
    [Prenom, Nom, Email, Telephone, Pays, NewsletterStr]);
  Output := ExecSQL(SQL);
  // psql retourne "id\nINSERT 0 1", on ne prend que la première ligne
  LineEnd := Pos(#10, Output);
  if LineEnd > 0 then
    Output := Copy(Output, 1, LineEnd - 1);
  Result := StrToIntDef(Trim(Output), 0);
end;

// Récupère les utilisateurs en JSON
function GetUsersJSON: string;
var
  SQL, Data: string;
  Lines: TStringList;
  i: Integer;
  Parts: TStringArray;
begin
  SQL := 'SELECT id, prenom, nom, email, telephone, pays, newsletter, date_inscription FROM users ORDER BY id';
  Data := ExecSQL(SQL);

  Result := '{"users":[';
  if Data <> '' then
  begin
    Lines := TStringList.Create;
    Lines.Text := Data;
    for i := 0 to Lines.Count - 1 do
    begin
      if Trim(Lines[i]) = '' then Continue;
      Parts := Lines[i].Split('|');
      if Length(Parts) >= 6 then
      begin
        if i > 0 then Result := Result + ',';
        Result := Result + Format(
          '{"id":%s,"prenom":"%s","nom":"%s","email":"%s","telephone":"%s","pays":"%s"}',
          [Parts[0], Parts[1], Parts[2], Parts[3], Parts[4], Parts[5]]);
      end;
    end;
    Lines.Free;
  end;
  Result := Result + ']}';
end;

// Compte les utilisateurs
function GetUserCount: Integer;
begin
  Result := StrToIntDef(ExecSQL('SELECT COUNT(*) FROM users'), 0);
end;

function URLDecode(const S: string): string;
var
  i: Integer;
  Ch: Char;
begin
  Result := '';
  i := 1;
  while i <= Length(S) do
  begin
    Ch := S[i];
    if Ch = '+' then
      Result := Result + ' '
    else if (Ch = '%') and (i + 2 <= Length(S)) then
    begin
      Result := Result + Chr(StrToIntDef('$' + Copy(S, i + 1, 2), 32));
      Inc(i, 2);
    end
    else
      Result := Result + Ch;
    Inc(i);
  end;
end;

function ParseFormField(const Data, FieldName: string): string;
var
  StartPos, EndPos: Integer;
  SearchStr: string;
begin
  Result := '';
  SearchStr := '&' + FieldName + '=';
  StartPos := Pos(SearchStr, Data);
  if StartPos > 0 then
    StartPos := StartPos + 1
  else
  begin
    SearchStr := FieldName + '=';
    if Copy(Data, 1, Length(SearchStr)) = SearchStr then
      StartPos := 1
    else
      Exit;
  end;
  StartPos := StartPos + Length(FieldName) + 1;
  EndPos := StartPos;
  while (EndPos <= Length(Data)) and (Data[EndPos] <> '&') do
    Inc(EndPos);
  Result := URLDecode(Copy(Data, StartPos, EndPos - StartPos));
end;

// Échappe les caractères SQL
function EscapeSQL(const S: string): string;
begin
  Result := StringReplace(S, '''', '''''', [rfReplaceAll]);
  Result := StringReplace(Result, '\', '\\', [rfReplaceAll]);
end;

function GetFormPage: string;
begin
  Result :=
'<!DOCTYPE html><html lang="fr"><head><meta charset="UTF-8">' +
'<meta name="viewport" content="width=device-width,initial-scale=1.0">' +
'<title>Inscription - PostgreSQL</title><style>' +
'*{box-sizing:border-box;font-family:sans-serif}' +
'body{background:linear-gradient(135deg,#336791,#1a3d5c);min-height:100vh;display:flex;justify-content:center;align-items:center;margin:0;padding:20px}' +
'.c{background:#fff;padding:40px;border-radius:10px;box-shadow:0 15px 35px rgba(0,0,0,.3);width:100%;max-width:450px}' +
'h1{text-align:center;color:#336791;margin-bottom:10px}' +
'.badge{display:block;text-align:center;background:#336791;color:#fff;padding:5px 15px;border-radius:20px;font-size:12px;margin-bottom:25px}' +
'.f{margin-bottom:20px}' +
'label{display:block;margin-bottom:8px;color:#555;font-weight:500}' +
'input,select{width:100%;padding:12px;border:2px solid #e1e1e1;border-radius:5px;font-size:16px}' +
'input:focus,select:focus{outline:none;border-color:#336791}' +
'button{width:100%;padding:15px;background:#336791;color:#fff;border:none;border-radius:5px;font-size:18px;cursor:pointer;font-weight:600}' +
'button:hover{background:#1a3d5c}' +
'.link{text-align:center;margin-top:20px}' +
'.link a{color:#336791;margin:0 10px}' +
'.req{color:#e74c3c}' +
'</style></head><body><div class="c">' +
'<h1>Inscription</h1>' +
'<span class="badge">PostgreSQL Database</span>' +
'<form action="/api/inscription" method="POST">' +
'<div class="f"><label>Prenom <span class="req">*</span></label><input type="text" name="prenom" required></div>' +
'<div class="f"><label>Nom <span class="req">*</span></label><input type="text" name="nom" required></div>' +
'<div class="f"><label>Email <span class="req">*</span></label><input type="email" name="email" required></div>' +
'<div class="f"><label>Telephone</label><input type="tel" name="telephone"></div>' +
'<div class="f"><label>Pays</label><select name="pays">' +
'<option value="">-- Choisir --</option><option value="FR">France</option><option value="BE">Belgique</option>' +
'<option value="CH">Suisse</option><option value="CA">Canada</option><option value="LU">Luxembourg</option></select></div>' +
'<div class="f"><label><input type="checkbox" name="newsletter" value="1"> Recevoir la newsletter</label></div>' +
'<button type="submit">S''inscrire</button>' +
'<p class="link"><a href="/api/users">Liste JSON</a> | <a href="/api/status">Status</a></p>' +
'</form></div></body></html>';
end;

function GetSuccessPage(const Prenom, Nom: string; Id: Integer): string;
begin
  Result :=
'<!DOCTYPE html><html><head><meta charset="UTF-8">' +
'<meta name="viewport" content="width=device-width,initial-scale=1.0">' +
'<title>Inscription reussie</title><style>' +
'body{background:linear-gradient(135deg,#336791,#1a3d5c);min-height:100vh;display:flex;justify-content:center;align-items:center;margin:0;font-family:sans-serif}' +
'.c{background:#fff;padding:40px;border-radius:10px;text-align:center;max-width:400px}' +
'.ok{color:#27ae60;font-size:60px}' +
'h1{color:#336791}' +
'a{display:inline-block;margin-top:20px;padding:12px 30px;background:#336791;color:#fff;text-decoration:none;border-radius:5px}' +
'</style></head><body><div class="c">' +
'<div class="ok">&#10004;</div>' +
'<h1>Bienvenue ' + Prenom + ' !</h1>' +
'<p>' + Prenom + ' ' + Nom + '</p>' +
'<p>ID: <strong>#' + IntToStr(Id) + '</strong></p>' +
'<p><em>Enregistre dans PostgreSQL</em></p>' +
'<a href="/">Retour</a></div></body></html>';
end;

procedure SendStr(Sock: LongInt; const S: string);
var
  Sent, Total, Len: Integer;
begin
  Total := 0;
  Len := Length(S);
  while Total < Len do
  begin
    Sent := fpSend(Sock, @S[Total + 1], Len - Total, 0);
    if Sent <= 0 then Break;
    Inc(Total, Sent);
  end;
end;

procedure SendResponse(Sock: LongInt; Code: Integer; const ContentType, Body: string);
var
  Status, Response: string;
begin
  case Code of
    200: Status := '200 OK';
    404: Status := '404 Not Found';
    500: Status := '500 Internal Server Error';
  else
    Status := '200 OK';
  end;
  Response := 'HTTP/1.1 ' + Status + #13#10 +
    'Content-Type: ' + ContentType + #13#10 +
    'Content-Length: ' + IntToStr(Length(Body)) + #13#10 +
    'Connection: close' + #13#10 +
    #13#10 + Body;
  SendStr(Sock, Response);
end;

procedure HandleClient(ClientSock: LongInt);
var
  Buffer: array[0..8191] of Char;
  Request, Method, Path, Body: string;
  BytesRead, i, BodyStart, NewId: Integer;
  Prenom, Nom, Email, Telephone, Pays: string;
  Newsletter: Boolean;
begin
  FillChar(Buffer, SizeOf(Buffer), 0);
  BytesRead := fpRecv(ClientSock, @Buffer, SizeOf(Buffer) - 1, 0);
  if BytesRead <= 0 then
  begin
    CloseSocket(ClientSock);
    Exit;
  end;

  Request := string(Buffer);
  i := Pos(' ', Request);
  if i = 0 then begin CloseSocket(ClientSock); Exit; end;
  Method := Copy(Request, 1, i - 1);
  Delete(Request, 1, i);
  i := Pos(' ', Request);
  if i = 0 then i := Pos(#13, Request);
  Path := Copy(Request, 1, i - 1);

  BodyStart := Pos(#13#10#13#10, string(Buffer));
  if BodyStart > 0 then
    Body := Copy(string(Buffer), BodyStart + 4, BytesRead)
  else
    Body := '';

  WriteLn(FormatDateTime('hh:nn:ss', Now), ' ', Method, ' ', Path);

  // Routes
  if (Path = '/') or (Path = '') then
    SendResponse(ClientSock, 200, 'text/html; charset=utf-8', GetFormPage)

  else if Path = '/api/users' then
    SendResponse(ClientSock, 200, 'application/json', GetUsersJSON)

  else if Path = '/api/status' then
    SendResponse(ClientSock, 200, 'application/json',
      Format('{"status":"running","database":"PostgreSQL","host":"%s","users":%d}',
        [DB_HOST, GetUserCount]))

  else if (Path = '/api/inscription') and (Method = 'POST') then
  begin
    Prenom := EscapeSQL(ParseFormField(Body, 'prenom'));
    Nom := EscapeSQL(ParseFormField(Body, 'nom'));
    Email := EscapeSQL(ParseFormField(Body, 'email'));
    Telephone := EscapeSQL(ParseFormField(Body, 'telephone'));
    Pays := EscapeSQL(ParseFormField(Body, 'pays'));
    Newsletter := ParseFormField(Body, 'newsletter') = '1';

    NewId := InsertUser(Prenom, Nom, Email, Telephone, Pays, Newsletter);

    if NewId > 0 then
    begin
      WriteLn('  -> #', NewId, ' ', Prenom, ' ', Nom, ' <', Email, '>');
      SendResponse(ClientSock, 200, 'text/html; charset=utf-8',
        GetSuccessPage(Prenom, Nom, NewId));
    end
    else
      SendResponse(ClientSock, 500, 'application/json',
        '{"error":"Erreur insertion base de donnees"}');
  end

  else
    SendResponse(ClientSock, 404, 'application/json', '{"error":"Not Found"}');

  CloseSocket(ClientSock);
end;

var
  ServerSock, ClientSock: LongInt;
  ServerAddr, ClientAddr: TInetSockAddr;
  ClientLen: TSockLen;
  OptVal: Integer;
  Port: Word;
begin
  // Configuration depuis les variables d'environnement
  DB_HOST := GetEnvironmentVariable('DB_HOST');
  if DB_HOST = '' then DB_HOST := 'localhost';
  DB_PORT := GetEnvironmentVariable('DB_PORT');
  if DB_PORT = '' then DB_PORT := '5432';
  DB_USER := GetEnvironmentVariable('DB_USER');
  if DB_USER = '' then DB_USER := 'delphi';
  DB_PASSWORD := GetEnvironmentVariable('DB_PASSWORD');
  if DB_PASSWORD = '' then DB_PASSWORD := 'delphi123';
  DB_NAME := GetEnvironmentVariable('DB_NAME');
  if DB_NAME = '' then DB_NAME := 'delphi_db';

  Port := 8080;

  WriteLn('=====================================');
  WriteLn(' Web Service Free Pascal + PostgreSQL');
  WriteLn('=====================================');
  WriteLn('Port: ', Port);
  WriteLn('Database: ', DB_HOST, ':', DB_PORT, '/', DB_NAME);
  WriteLn('-------------------------------------');

  // Test connexion DB
  WriteLn('Test connexion PostgreSQL...');
  if ExecSQL('SELECT 1') = '1' then
    WriteLn('  -> Connexion OK!')
  else
    WriteLn('  -> ATTENTION: Connexion echouee');

  WriteLn('Utilisateurs: ', GetUserCount);
  WriteLn('-------------------------------------');

  ServerSock := fpSocket(AF_INET, SOCK_STREAM, 0);
  if ServerSock = -1 then begin WriteLn('Erreur socket'); Halt(1); end;

  OptVal := 1;
  fpSetSockOpt(ServerSock, SOL_SOCKET, SO_REUSEADDR, @OptVal, SizeOf(OptVal));

  FillChar(ServerAddr, SizeOf(ServerAddr), 0);
  ServerAddr.sin_family := AF_INET;
  ServerAddr.sin_port := htons(Port);
  ServerAddr.sin_addr.s_addr := 0;

  if fpBind(ServerSock, @ServerAddr, SizeOf(ServerAddr)) = -1 then
  begin WriteLn('Erreur bind'); Halt(1); end;

  if fpListen(ServerSock, 10) = -1 then
  begin WriteLn('Erreur listen'); Halt(1); end;

  WriteLn('Serveur pret: http://localhost:', Port, '/');

  while True do
  begin
    ClientLen := SizeOf(ClientAddr);
    ClientSock := fpAccept(ServerSock, @ClientAddr, @ClientLen);
    if ClientSock >= 0 then
      HandleClient(ClientSock);
  end;
end.
