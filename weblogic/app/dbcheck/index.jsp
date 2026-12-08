<%@ page import="javax.naming.*,javax.sql.*,java.sql.*" contentType="text/plain" %><%
// One database round trip through the WebLogic data source jdbc/nobetci.
long t0 = System.currentTimeMillis();
DataSource ds = (DataSource) new InitialContext().lookup("jdbc/nobetci");
try (Connection c = ds.getConnection(); Statement s = c.createStatement(); ResultSet r = s.executeQuery("select now()")) {
  r.next();
  out.println("ok db_time=" + r.getString(1) + " ms=" + (System.currentTimeMillis() - t0));
}
%>
